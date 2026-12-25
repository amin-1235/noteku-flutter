import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/remote_config_service.dart';

/// Error with a user-facing Indonesian message.
class AuthException implements Exception {
  const AuthException(this.pesan);

  final String pesan;

  String get message => pesan;

  @override
  String toString() => pesan;
}

/// Authenticated user returned by `/v1/auth/login` and `/v1/auth/register`.
@immutable
class AuthUser {
  const AuthUser({this.id, required this.nama, required this.email});

  final String? id;
  final String nama;
  final String email;

  String get initial {
    final trimmed = nama.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? json['_id'];
    final nama = (json['nama'] ?? json['name'] ?? '').toString();
    final email = (json['email'] ?? '').toString();
    return AuthUser(
      id: rawId?.toString(),
      nama: nama.trim().isEmpty ? email.split('@').first : nama,
      email: email,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'nama': nama,
        'email': email,
      };
}

/// Result of a successful login or registration.
@immutable
class AuthResult {
  const AuthResult({required this.token, required this.user});

  final String token;
  final AuthUser user;
}

/// Auth API client + secure token storage.
///
/// - `POST /v1/auth/login`    `{email, password}`
/// - `POST /v1/auth/register` `{nama, email, password}`
/// - 10-second timeout for every request
/// - network failures throw [AuthException] with the exact offline message
class AuthService {
  AuthService({
    FlutterSecureStorage? storage,
    http.Client? client,
    String baseUrl = apiBaseUrl,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _client = client ?? http.Client(),
        _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  static const String tokenKey = 'noteku_auth_token';
  static const String userKey = 'noteku_auth_user';
  static const Duration requestTimeout = Duration(seconds: 10);
  static const String offlineMessage =
      'Tidak dapat terhubung ke server. Periksa kuota internet.';

  final FlutterSecureStorage _storage;
  final http.Client _client;
  final String _baseUrl;

  /// Logs in and persists the returned token + user.
  Future<AuthResult> login(String email, String password) async {
    final payload = await _post('/v1/auth/login', {
      'email': email.trim(),
      'password': password,
    });
    return _completeAuth(payload, fallbackEmail: email.trim());
  }

  /// Registers a new account, then persists the returned token + user.
  Future<AuthResult> register(
    String nama,
    String email,
    String password,
  ) async {
    final payload = await _post('/v1/auth/register', {
      'nama': nama.trim(),
      'email': email.trim(),
      'password': password,
    });
    return _completeAuth(payload, fallbackEmail: email.trim());
  }

  Future<String?> getToken() async {
    try {
      final token = await _storage.read(key: tokenKey);
      if (token == null || token.trim().isEmpty) return null;
      return token;
    } catch (error) {
      debugPrint('AuthService: gagal membaca token ($error)');
      return null;
    }
  }

  /// Removes token and cached user from secure storage.
  Future<void> logout() async {
    try {
      await _storage.delete(key: tokenKey);
      await _storage.delete(key: userKey);
    } catch (error) {
      debugPrint('AuthService: gagal menghapus token ($error)');
    }
  }

  /// True when a token exists and its JWT payload is not expired.
  Future<bool> isLoggedIn() async {
    final token = await getToken();
    if (token == null) return false;
    return isJwtValid(token);
  }

  /// Reads the cached user saved during login/register.
  Future<AuthUser?> getStoredUser() async {
    try {
      final raw = await _storage.read(key: userKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return AuthUser.fromJson(Map<String, dynamic>.from(decoded));
    } catch (error) {
      debugPrint('AuthService: gagal membaca user tersimpan ($error)');
      return null;
    }
  }

  /// Checks the JWT `exp` claim (seconds since epoch) without extra packages.
  static bool isJwtValid(String token, {DateTime? now}) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(decoded);
      if (payload is! Map) return false;
      final exp = payload['exp'];
      if (exp is! num) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        (exp * 1000).round(),
        isUtc: true,
      );
      return (now ?? DateTime.now()).toUtc().isBefore(expiry);
    } catch (_) {
      return false;
    }
  }

  Future<AuthResult> _completeAuth(
    Map<String, dynamic> payload, {
    required String fallbackEmail,
  }) async {
    final rawToken = payload['token'];
    if (rawToken is! String || rawToken.trim().isEmpty) {
      throw const AuthException('Token tidak ditemukan pada respons server.');
    }
    final rawUser = payload['user'];
    final user = rawUser is Map
        ? AuthUser.fromJson(Map<String, dynamic>.from(rawUser))
        : AuthUser(
            nama: fallbackEmail.split('@').first,
            email: fallbackEmail,
          );
    try {
      await _storage.write(key: tokenKey, value: rawToken);
      await _storage.write(key: userKey, value: jsonEncode(user.toJson()));
    } catch (error) {
      debugPrint('AuthService: gagal menyimpan sesi ($error)');
      throw const AuthException('Gagal menyimpan sesi login di perangkat.');
    }
    return AuthResult(token: rawToken, user: user);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final uri = Uri.parse('$_baseUrl$path');
    http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw const AuthException(offlineMessage);
    } catch (error) {
      debugPrint('AuthService: request $uri gagal ($error)');
      throw const AuthException(offlineMessage);
    }

    Map<String, dynamic>? payload;
    if (response.body.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        payload = null;
      }
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      if (payload == null) {
        throw const AuthException('Respons server tidak valid.');
      }
      return payload;
    }

    final dynamic rawMessage =
        payload?['message'] ?? payload?['pesan'] ?? payload?['error'];
    if (rawMessage is String && rawMessage.trim().isNotEmpty) {
      throw AuthException(rawMessage.trim());
    }
    throw AuthException('Permintaan gagal (HTTP ${response.statusCode}).');
  }
}
