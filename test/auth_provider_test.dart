import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noteku_app/core/config/server_status.dart';
import 'package:noteku_app/features/auth/data/auth_provider.dart';
import 'package:noteku_app/features/auth/data/auth_service.dart';

String _jwtWithExp(int expSeconds) {
  String encode(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${encode({'sub': 'usr_ain_0001', 'exp': expSeconds})}.signature';
}

String _validToken() {
  final exp =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000;
  return _jwtWithExp(exp);
}

Map<String, String> _storedSession(String token) => {
      AuthService.tokenKey: token,
      AuthService.userKey: jsonEncode({
        'id': 'usr_ain_0001',
        'nama': 'Ain',
        'email': 'ain@noteku.com',
      }),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('init memvalidasi token ke /v1/auth/me dan memperbarui user', () async {
    final token = _validToken();
    FlutterSecureStorage.setMockInitialValues(_storedSession(token));
    final service = AuthService(
      baseUrl: 'http://api.noteku.test',
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/auth/me');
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
    final status = ServerStatusNotifier()..markOffline();
    final notifier = AuthNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    await notifier.init();
    expect(notifier.state.status, AuthStatus.authenticated);
    expect(notifier.state.user?.nama, 'Ain');

    await pumpEventQueue();

    expect(notifier.state.user?.nama, 'Ain Terbaru');
    expect(status.state, ServerConnectionStatus.connected);
    expect((await service.getStoredUser())?.nama, 'Ain Terbaru');
  });

  test('validasi server 401 menghapus sesi dan menampilkan pesan berakhir',
      () async {
    FlutterSecureStorage.setMockInitialValues(_storedSession(_validToken()));
    final service = AuthService(
      baseUrl: 'http://api.noteku.test',
      client: MockClient((_) async => http.Response(
            jsonEncode({'message': AuthService.sessionExpiredMessage}),
            401,
            headers: {'content-type': 'application/json'},
          )),
    );
    final status = ServerStatusNotifier()..markOffline();
    final notifier = AuthNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    await notifier.init();
    await pumpEventQueue();

    expect(notifier.state.status, AuthStatus.unauthenticated);
    expect(notifier.state.error, AuthService.sessionExpiredMessage);
    expect(await service.getToken(), isNull);
    expect(await service.getStoredUser(), isNull);
    expect(status.state, ServerConnectionStatus.connected);
  });

  test('validasi offline mempertahankan sesi lokal', () async {
    final token = _validToken();
    FlutterSecureStorage.setMockInitialValues(_storedSession(token));
    final service = AuthService(
      baseUrl: 'http://api.noteku.test',
      client: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );
    final status = ServerStatusNotifier()..markChecking();
    final notifier = AuthNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    await notifier.init();
    await pumpEventQueue();

    expect(notifier.state.status, AuthStatus.authenticated);
    expect(notifier.state.user?.email, 'ain@noteku.com');
    expect(await service.getToken(), token);
    expect(status.state, ServerConnectionStatus.offline);
  });

  test('updateProfile offline menyimpan perubahan profil secara lokal',
      () async {
    final token = _validToken();
    FlutterSecureStorage.setMockInitialValues(_storedSession(token));
    final service = AuthService(
      baseUrl: 'http://api.noteku.test',
      client: MockClient((request) async {
        if (request.url.path == '/v1/auth/me') {
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'usr_ain_0001',
                'nama': 'Ain',
                'email': 'ain@noteku.com',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        throw http.ClientException('offline');
      }),
    );
    final status = ServerStatusNotifier();
    final notifier = AuthNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    await notifier.init();
    await pumpEventQueue();

    final result = await notifier.updateProfile(
      nama: 'Ain Offline',
      email: 'ain.offline@noteku.com',
    );

    expect(result, ProfileSyncResult.offline);
    expect(notifier.state.user?.nama, 'Ain Offline');
    expect(notifier.state.user?.email, 'ain.offline@noteku.com');
    expect((await service.getStoredUser())?.nama, 'Ain Offline');
    expect(status.state, ServerConnectionStatus.offline);
  });

  test('login sukses menandai server terhubung', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = AuthService(
      baseUrl: 'http://api.noteku.test',
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'token': _validToken(),
              'user': {
                'id': 'usr_ain_0001',
                'nama': 'Ain',
                'email': 'ain@noteku.com',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          )),
    );
    final status = ServerStatusNotifier()..markOffline();
    final notifier = AuthNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    await notifier.login('ain@noteku.com', 'password123');

    expect(notifier.state.status, AuthStatus.authenticated);
    expect(status.state, ServerConnectionStatus.connected);
  });
}
