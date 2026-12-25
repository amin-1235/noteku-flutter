import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noteku_app/features/auth/data/auth_service.dart';

String _jwtWithExp(int expSeconds) {
  String encode(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': 'u1', 'exp': expSeconds})}.signature';
}

void main() {
  group('AuthService.isJwtValid', () {
    test('menerima token dengan exp di masa depan', () {
      final now = DateTime.utc(2026, 12, 25, 12);
      final exp =
          now.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
      expect(AuthService.isJwtValid(_jwtWithExp(exp), now: now), isTrue);
    });

    test('menolak token kedaluwarsa', () {
      final now = DateTime.utc(2026, 12, 25, 12);
      final exp =
          now.subtract(const Duration(seconds: 1)).millisecondsSinceEpoch ~/
              1000;
      expect(AuthService.isJwtValid(_jwtWithExp(exp), now: now), isFalse);
    });

    test('menolak token rusak atau tanpa exp', () {
      expect(AuthService.isJwtValid('bukan-jwt'), isFalse);
      expect(AuthService.isJwtValid('a.b.c'), isFalse);
      final encode = base64Url.encode(utf8.encode(jsonEncode({'sub': 'u1'})));
      expect(AuthService.isJwtValid('x.$encode.y'), isFalse);
    });
  });

  group('AuthService HTTP', () {
    test('error jaringan memakai pesan offline yang diminta', () async {
      final service = AuthService(
        client: MockClient((_) async {
          throw http.ClientException('offline');
        }),
      );
      await expectLater(
        service.login('ain@noteku.com', 'password123'),
        throwsA(
          isA<AuthException>().having(
            (error) => error.message,
            'message',
            'Tidak dapat terhubung ke server. Periksa kuota internet.',
          ),
        ),
      );
    });

    test('meneruskan pesan error dari server (401)', () async {
      final service = AuthService(
        client: MockClient((_) async {
          return http.Response(
            jsonEncode({'message': 'Email atau password salah.'}),
            401,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await expectLater(
        service.login('ain@noteku.com', 'salah'),
        throwsA(
          isA<AuthException>().having(
            (error) => error.message,
            'message',
            'Email atau password salah.',
          ),
        ),
      );
    });

    test('register mengirim payload nama, email, password ke endpoint benar',
        () async {
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'https://api.noteku.test/',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({'message': 'Berhenti di sini untuk uji payload.'}),
            400,
          );
        }),
      );
      await expectLater(
        service.register('Budi', ' budi@kampus.ac.id ', 'rahasia123'),
        throwsA(isA<AuthException>()),
      );
      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(
          captured!.url.toString(), 'https://api.noteku.test/v1/auth/register');
      expect(jsonDecode(captured!.body), {
        'nama': 'Budi',
        'email': 'budi@kampus.ac.id',
        'password': 'rahasia123',
      });
    });

    test('login 200 menyimpan token + user dan logout menghapusnya', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final exp =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final token = _jwtWithExp(exp);
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'http://api.noteku.test',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'token': token,
              'user': {
                'id': 'usr_ain_0001',
                'nama': 'Ain',
                'email': 'ain@noteku.com',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final result = await service.login('ain@noteku.com', 'password123');

      expect(captured!.url.toString(), 'http://api.noteku.test/v1/auth/login');
      expect(jsonDecode(captured!.body), {
        'email': 'ain@noteku.com',
        'password': 'password123',
      });
      expect(result.token, token);
      expect(result.user.nama, 'Ain');
      expect(await service.getToken(), token);
      expect((await service.getStoredUser())?.email, 'ain@noteku.com');
      expect(await service.isLoggedIn(), isTrue);

      await service.logout();

      expect(await service.getToken(), isNull);
      expect(await service.getStoredUser(), isNull);
      expect(await service.isLoggedIn(), isFalse);
    });

    test('register 200 menyimpan sesi hasil auto-login', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final exp =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final token = _jwtWithExp(exp);
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'http://api.noteku.test',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'token': token,
              'user': {
                'id': 'u2',
                'nama': 'Budi',
                'email': 'budi@kampus.ac.id',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final result =
          await service.register('Budi', 'budi@kampus.ac.id', 'rahasia123');

      expect(
          captured!.url.toString(), 'http://api.noteku.test/v1/auth/register');
      expect(result.user.nama, 'Budi');
      expect(await service.isLoggedIn(), isTrue);
      expect((await service.getStoredUser())?.nama, 'Budi');
    });

    test('fetchCurrentUser memanggil GET /v1/auth/me dengan Bearer token',
        () async {
      final exp =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final token = _jwtWithExp(exp);
      FlutterSecureStorage.setMockInitialValues({
        AuthService.tokenKey: token,
      });
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'http://api.noteku.test',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'usr_ain_0001',
                'nama': 'Ain Terbaru',
                'email': 'ain@noteku.com',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final user = await service.fetchCurrentUser();

      expect(captured, isNotNull);
      expect(captured!.method, 'GET');
      expect(captured!.url.toString(), 'http://api.noteku.test/v1/auth/me');
      final authHeader = captured!.headers.entries
          .firstWhere((entry) => entry.key.toLowerCase() == 'authorization')
          .value;
      expect(authHeader, 'Bearer $token');
      expect(user.nama, 'Ain Terbaru');
      expect(user.email, 'ain@noteku.com');
    });

    test('fetchCurrentUser meneruskan 401 sebagai sesi berakhir', () async {
      final exp =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      FlutterSecureStorage.setMockInitialValues({
        AuthService.tokenKey: _jwtWithExp(exp),
      });
      final service = AuthService(
        baseUrl: 'http://api.noteku.test',
        client: MockClient((_) async => http.Response(
              jsonEncode({'message': AuthService.sessionExpiredMessage}),
              401,
              headers: {'content-type': 'application/json'},
            )),
      );

      await expectLater(
        service.fetchCurrentUser(),
        throwsA(
          isA<AuthException>()
              .having((error) => error.statusCode, 'statusCode', 401)
              .having(
                (error) => error.message,
                'message',
                AuthService.sessionExpiredMessage,
              ),
        ),
      );
    });

    test('updateProfile mengirim PUT /v1/auth/profile dan memperbarui cache',
        () async {
      final exp =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final token = _jwtWithExp(exp);
      FlutterSecureStorage.setMockInitialValues({
        AuthService.tokenKey: token,
        AuthService.userKey: jsonEncode({
          'id': 'usr_ain_0001',
          'nama': 'Ain',
          'email': 'ain@noteku.com',
        }),
      });
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'http://api.noteku.test/',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'usr_ain_0001',
                'nama': 'Ain Baru',
                'email': 'ain.baru@noteku.com',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final updated = await service.updateProfile(
        nama: ' Ain Baru ',
        email: ' Ain.Baru@Noteku.com ',
      );

      expect(captured!.method, 'PUT');
      expect(
        captured!.url.toString(),
        'http://api.noteku.test/v1/auth/profile',
      );
      expect(jsonDecode(captured!.body), {
        'nama': 'Ain Baru',
        'email': 'ain.baru@noteku.com',
      });
      final authHeader = captured!.headers.entries
          .firstWhere((entry) => entry.key.toLowerCase() == 'authorization')
          .value;
      expect(authHeader, 'Bearer $token');
      expect(updated.nama, 'Ain Baru');
      expect((await service.getStoredUser())?.email, 'ain.baru@noteku.com');
    });

    test('logout memberi tahu server dan tetap menghapus sesi lokal', () async {
      final exp =
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final token = _jwtWithExp(exp);
      FlutterSecureStorage.setMockInitialValues({
        AuthService.tokenKey: token,
        AuthService.userKey: jsonEncode({
          'id': 'usr_ain_0001',
          'nama': 'Ain',
          'email': 'ain@noteku.com',
        }),
      });
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'http://api.noteku.test',
        client: MockClient((request) async {
          captured = request;
          throw http.ClientException('offline saat logout');
        }),
      );

      await service.logout();

      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(
        captured!.url.toString(),
        'http://api.noteku.test/v1/auth/logout',
      );
      final authHeader = captured!.headers.entries
          .firstWhere((entry) => entry.key.toLowerCase() == 'authorization')
          .value;
      expect(authHeader, 'Bearer $token');
      expect(await service.getToken(), isNull);
      expect(await service.getStoredUser(), isNull);
    });
  });
}
