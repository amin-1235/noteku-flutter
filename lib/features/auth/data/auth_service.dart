import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/remote_config_service.dart';

/// Error with a user-facing Indonesian message.
class AuthException implements Exception {
  const AuthException(
    this.pesan, {
    this.statusCode,
    this.isOffline = false,
  });

  final String pesan;

  /// HTTP status from the server when available.
  final int? statusCode;

  /// True when the request failed because the server could not be reached.
  final bool isOffline;

  bool get isUnauthorized => statusCode == 401;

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
      nama: nama.trim().isEmpty ? email.split('@').first : nama.trim(),
      email: email.trim(),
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
/// - `GET  /v1/auth/me`       validates the stored Bearer token
/// - `PUT  /v1/auth/profile`  updates the signed-in account
/// - `POST /v1/auth/logout`   best-effort notification to the server
/// - 10-second timeout for every auth request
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
  static const Duration logoutTimeout = Duration(seconds: 3);
  static const String offlineMessage =
      'Tidak dapat terhubung ke server. Periksa kuota internet.';
  static const String sessionExpiredMessage =
      'Sesi berakhir. Silakan masuk kembali.';

  final FlutterSecureStorage _storage;
  final http.Client _client;
  final String _baseUrl;

  /// Logs in and persists the returned token + user.
  Future<AuthResult> login(String email, String password) async {
    final normalizedEmail = email.trim().toLowerCase();
    final payload = await _requestJson(
      'POST',
      '/v1/auth/login',
      body: {
        'email': normalizedEmail,
        'password': password,
      },
    );
    return _completeAuth(payload, fallbackEmail: normalizedEmail);
  }

  /// Registers a new account, then persists the returned token + user.
  Future<AuthResult> register(
    String nama,
    String email,
    String password,
  ) async {
    final normalizedEmail = email.trim().toLowerCase();
    final payload = await _requestJson(
      'POST',
      '/v1/auth/register',
      body: {
        'nama': nama.trim(),
        'email': normalizedEmail,
        'password': password,
      },
    );
    return _completeAuth(payload, fallbackEmail: normalizedEmail);
  }

  Future<String?> getToken() async {
    try {
      final token = await _storage.read(key: tokenKey);
      if (token == null || token.trim().isEmpty) return null;
      return token.trim();
    } catch (error) {
      debugPrint('AuthService: gagal membaca token ($error)');
      return null;
    }
  }

  /// Reads the cached user saved during login/register or `/v1/auth/me`.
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

  /// Persists the latest user profile in secure storage (best effort).
  Future<void> saveUser(AuthUser user) async {
    try {
      await _storage.write(key: userKey, value: jsonEncode(user.toJson()));
    } catch (error) {
      debugPrint('AuthService: gagal memperbarui user tersimpan ($error)');
    }
  }

  /// Removes token and cached user from this device only (no network call).
  Future<void> clearLocalSession() async {
    try {
      await _storage.delete(key: tokenKey);
    } catch (error) {
      debugPrint('AuthService: gagal menghapus token ($error)');
    }
    try {
      await _storage.delete(key: userKey);
    } catch (error) {
      debugPrint('AuthService: gagal menghapus user tersimpan ($error)');
    }
  }

  /// Removes the local session, then notifies the server (best effort).
  Future<void> logout() async {
    String? token;
    try {
      token = await _storage.read(key: tokenKey);
    } catch (error) {
      debugPrint('AuthService: gagal membaca token saat keluar ($error)');
    }
    await clearLocalSession();
    if (token != null && token.trim().isNotEmpty) {
      await _notifyServerLogout(token.trim());
    }
  }

  /// True when a token exists and its JWT payload is not expired.
  Future<bool> isLoggedIn() async {
    final token = await getToken();
    if (token == null) return false;
    return isJwtValid(token);
  }

  /// Validates the stored token against `GET /v1/auth/me`.
  ///
  /// Throws [AuthException] with status 401 when the session is rejected and
  /// with `isOffline == true` when the server cannot be reached.
  Future<AuthUser> fetchCurrentUser() async {
    final token = await getToken();
    if (token == null) {
      throw const AuthException(sessionExpiredMessage, statusCode: 401);
    }
    final payload = await _requestJson('GET', '/v1/auth/me', token: token);
    return _parseUser(payload['user']);
  }

  /// Updates the signed-in account on the server and caches the new user.
  Future<AuthUser> updateProfile({
    required String nama,
    required String email,
  }) async {
    final token = await getToken();
    if (token == null) {
      throw const AuthException(sessionExpiredMessage, statusCode: 401);
    }
    final payload = await _requestJson(
      'PUT',
      '/v1/auth/profile',
      token: token,
      body: {
        'nama': nama.trim(),
        'email': email.trim().toLowerCase(),
      },
    );
    final user = _parseUser(payload['user']);
    await saveUser(user);
    return user;
  }

  /// Checks the JWT `exp` claim (seconds since epoch) without extra packages.
  static bool isJwtValid(String token, {DateTime? now}) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    if (parts[0].isEmpty || parts[1].isEmpty || parts[2].isEmpty) return false;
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

  AuthUser _parseUser(Object? rawUser) {
    if (rawUser is! Map) {
      throw const AuthException('Respons server tidak valid.');
    }
    final user = AuthUser.fromJson(Map<String, dynamic>.from(rawUser));
    if (user.email.isEmpty) {
      throw const AuthException('Respons server tidak valid.');
    }
    return user;
  }

  Future<AuthResult> _completeAuth(
    Map<String, dynamic> payload, {
    required String fallbackEmail,
  }) async {
    final rawToken = payload['token'];
    if (rawToken is! String || rawToken.trim().isEmpty) {
      throw const AuthException('Token tidak ditemukan pada respons server.');
    }
    final token = rawToken.trim();
    if (!isJwtValid(token)) {
      throw const AuthException('Token dari server tidak valid.');
    }
    final rawUser = payload['user'];
    final user = rawUser is Map
        ? AuthUser.fromJson(Map<String, dynamic>.from(rawUser))
        : AuthUser(
            nama: fallbackEmail.split('@').first,
            email: fallbackEmail,
          );
    try {
      await _storage.write(key: tokenKey, value: token);
      await _storage.write(key: userKey, value: jsonEncode(user.toJson()));
    } catch (error) {
      debugPrint('AuthService: gagal menyimpan sesi ($error)');
      await clearLocalSession();
      throw const AuthException('Gagal menyimpan sesi login di perangkat.');
    }
    return AuthResult(token: token, user: user);
  }

  Future<void> _notifyServerLogout(String token) async {
    try {
      await _client.post(
        Uri.parse('$_baseUrl/v1/auth/logout'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ).timeout(logoutTimeout);
    } catch (error) {
      // The local session is already gone; server logout is best effort.
      debugPrint('AuthService: notifikasi logout dilewati ($error)');
    }
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final encodedBody = body == null ? null : jsonEncode(body);

    http.Response response;
    try {
      final future = switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'PUT' => _client.put(uri, headers: headers, body: encodedBody),
        _ => _client.post(uri, headers: headers, body: encodedBody),
      };
      response = await future.timeout(requestTimeout);
    } on TimeoutException {
      throw const AuthException(offlineMessage, isOffline: true);
    } catch (error) {
      debugPrint('AuthService: request $uri gagal ($error)');
      throw const AuthException(offlineMessage, isOffline: true);
    }

    Map<String, dynamic>? payload;
    if (response.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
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
      throw AuthException(
        rawMessage.trim(),
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode == 401) {
      throw const AuthException(sessionExpiredMessage, statusCode: 401);
    }
    throw AuthException(
      'Permintaan gagal (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }
}
