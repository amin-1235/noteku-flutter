import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/core/config/remote_config_provider.dart';
import 'package:noteku_app/core/config/remote_config_service.dart';
import 'package:noteku_app/core/updater/update_gate.dart';
import 'package:noteku_app/features/auth/data/auth_provider.dart';
import 'package:noteku_app/features/auth/data/auth_service.dart';

class _FakeRemoteConfigService extends RemoteConfigService {
  @override
  Future<RemoteConfig> loadLocalConfig() async => RemoteConfig.defaultConfig();

  @override
  Future<RemoteConfig?> fetchConfig() async => null;

  @override
  Future<void> saveConfig(RemoteConfig config) async {}
}

class _FakeAuthService extends AuthService {
  AuthUser? _user;
  bool _guest = false;
  int loginCalls = 0;
  int registerCalls = 0;
  String? lastNama;
  String? lastEmail;

  @override
  Future<bool> isLoggedIn() async => _user != null && !_guest;

  @override
  Future<AuthUser?> getStoredUser() async => _user;

  @override
  Future<AuthResult> login(String email, String password) async {
    loginCalls++;
    if (email == 'salah@noteku.com') {
      throw const AuthException('Email atau password salah.');
    }
    _guest = false;
    _user = AuthUser(id: 'u1', nama: 'Ain', email: email);
    return AuthResult(token: 'token', user: _user!);
  }

  @override
  Future<AuthResult> register(
      String nama, String email, String password) async {
    registerCalls++;
    lastNama = nama;
    lastEmail = email;
    _guest = false;
    _user = AuthUser(id: 'u2', nama: nama, email: email);
    return AuthResult(token: 'token', user: _user!);
  }

  @override
  Future<void> logout() async {
    _user = null;
    _guest = false;
  }
}

class _DashboardStub extends ConsumerWidget {
  const _DashboardStub();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Column(
        children: [
          const Text('DASHBOARD_STUB'),
          TextButton(
            onPressed: () => ref.read(authProvider.notifier).logout(),
            child: const Text('LOGOUT_STUB'),
          ),
        ],
      ),
    );
  }
}

Widget _app(_FakeAuthService authService) {
  return ProviderScope(
    overrides: [
      remoteConfigServiceProvider.overrideWithValue(
        _FakeRemoteConfigService(),
      ),
      authServiceProvider.overrideWithValue(authService),
    ],
    child: const MaterialApp(
      home: UpdateGate(child: _DashboardStub()),
    ),
  );
}

void main() {
  testWidgets('tanpa token: UpdateGate menampilkan LoginScreen',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthService()));
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke NoteKu'), findsOneWidget);
    expect(find.text('DASHBOARD_STUB'), findsNothing);
  });

  testWidgets(
      'mode tamu membuka dashboard lewat UpdateGate dan logout kembali ke login',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthService()));
    await tester.pumpAndSettle();

    final guestButton = find.text('Masuk sebagai Tamu (Offline)');
    await tester.ensureVisible(guestButton);
    await tester.pumpAndSettle();
    await tester.tap(guestButton);
    await tester.pumpAndSettle();
    expect(find.text('DASHBOARD_STUB'), findsOneWidget);
    expect(find.text('Masuk ke NoteKu'), findsNothing);

    await tester.tap(find.text('LOGOUT_STUB'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke NoteKu'), findsOneWidget);
    expect(find.text('DASHBOARD_STUB'), findsNothing);
  });

  testWidgets('login sukses mengganti LoginScreen dengan dashboard',
      (tester) async {
    final auth = _FakeAuthService();
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'ain@noteku.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();

    expect(auth.loginCalls, 1);
    expect(find.text('DASHBOARD_STUB'), findsOneWidget);
    expect(find.text('Masuk ke NoteKu'), findsNothing);
  });

  testWidgets('login gagal menampilkan error inline dari state.error',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthService()));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'salah@noteku.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();

    expect(find.text('Email atau password salah.'), findsOneWidget);
    expect(find.text('Masuk ke NoteKu'), findsOneWidget);
  });

  testWidgets('register auto-login lalu kembali ke root dan membuka dashboard',
      (tester) async {
    final auth = _FakeAuthService();
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Belum punya akun? Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('Buat Akun NoteKu'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Budi Santoso');
    await tester.enterText(fields.at(1), 'budi@kampus.ac.id');
    await tester.enterText(fields.at(2), 'rahasia123');
    await tester.enterText(fields.at(3), 'rahasia123');
    final registerButton = find.widgetWithText(FilledButton, 'Daftar');
    await tester.ensureVisible(registerButton);
    await tester.pumpAndSettle();
    await tester.tap(registerButton);
    await tester.pumpAndSettle();

    expect(auth.registerCalls, 1);
    expect(auth.lastNama, 'Budi Santoso');
    expect(auth.lastEmail, 'budi@kampus.ac.id');
    expect(find.text('DASHBOARD_STUB'), findsOneWidget);
    expect(find.text('Buat Akun NoteKu'), findsNothing);

    // Logout dari dashboard tetap kembali ke LoginScreen (root UpdateGate utuh).
    await tester.tap(find.text('LOGOUT_STUB'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke NoteKu'), findsOneWidget);
  });
}
