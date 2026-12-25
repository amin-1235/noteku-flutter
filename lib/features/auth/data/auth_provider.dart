import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_service.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Immutable auth snapshot consumed by [UpdateGate], Login/Register and
/// Settings.
@immutable
class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.error,
    this.isGuest = false,
    this.loading = false,
  });

  final AuthStatus status;
  final AuthUser? user;
  final String? error;

  /// True when the user chose "Masuk sebagai Tamu (Offline)".
  final bool isGuest;
  final bool loading;

  bool get isAuthenticated => status == AuthStatus.authenticated;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    String? error,
    bool clearError = false,
    bool? isGuest,
    bool? loading,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: clearError ? null : (error ?? this.error),
      isGuest: isGuest ?? this.isGuest,
      loading: loading ?? this.loading,
    );
  }
}

/// Injectable auth service (overridable in tests).
final authServiceProvider = Provider<AuthService>((ref) => AuthService());

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._service) : super(const AuthState());

  final AuthService _service;

  /// Checks the secure-storage token on startup.
  Future<void> init() async {
    try {
      final valid = await _service.isLoggedIn();
      if (valid) {
        final user = await _service.getStoredUser();
        state = AuthState(status: AuthStatus.authenticated, user: user);
      } else {
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } catch (error) {
      debugPrint('AuthNotifier.init: gagal memeriksa token ($error)');
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login(String email, String password) async {
    state = state.copyWith(clearError: true, loading: true, isGuest: false);
    try {
      final result = await _service.login(email, password);
      state = AuthState(
        status: AuthStatus.authenticated,
        user: result.user,
      );
    } on AuthException catch (error) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: error.pesan,
      );
    } catch (error) {
      debugPrint('AuthNotifier.login: $error');
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Terjadi kesalahan. Silakan coba lagi.',
      );
    }
  }

  Future<void> register(String nama, String email, String password) async {
    state = state.copyWith(clearError: true, loading: true, isGuest: false);
    try {
      final result = await _service.register(nama, email, password);
      state = AuthState(
        status: AuthStatus.authenticated,
        user: result.user,
      );
    } on AuthException catch (error) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: error.pesan,
      );
    } catch (error) {
      debugPrint('AuthNotifier.register: $error');
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Terjadi kesalahan. Silakan coba lagi.',
      );
    }
  }

  Future<void> logout() async {
    await _service.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Offline/guest mode: opens the dashboard without a token.
  void enterGuest() {
    state = const AuthState(status: AuthStatus.authenticated, isGuest: true);
  }

  void clearError() {
    if (state.error != null) state = state.copyWith(clearError: true);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(ref.watch(authServiceProvider)),
);
