import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/server_status.dart';
import 'auth_service.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Result of syncing a profile edit with the auth account.
enum ProfileSyncResult { synced, offline, guest }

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
  AuthNotifier(this._service, {ServerStatusNotifier? serverStatus})
      : _serverStatus = serverStatus,
        super(const AuthState());

  final AuthService _service;
  final ServerStatusNotifier? _serverStatus;

  /// Checks the secure-storage token on startup, then validates it with
  /// `GET /v1/auth/me` in the background.
  ///
  /// The local check keeps startup fast and offline-first: a valid token opens
  /// the dashboard even without internet. If the server later rejects the
  /// session (401), the stored session is cleared and the state becomes
  /// unauthenticated with [AuthService.sessionExpiredMessage].
  Future<void> init() async {
    try {
      final valid = await _service.isLoggedIn();
      if (!valid) {
        // Remove stale/expired credentials without waiting for the network.
        await _service.clearLocalSession();
        if (!mounted) return;
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }
      final user = await _service.getStoredUser();
      if (!mounted) return;
      state = AuthState(status: AuthStatus.authenticated, user: user);
      unawaited(_validateSession());
    } catch (error) {
      debugPrint('AuthNotifier.init: gagal memeriksa token ($error)');
      if (mounted) {
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    }
  }

  /// Validates the current token online without blocking startup. Network
  /// failures keep the cached session (offline mode); only a 401 logs out.
  Future<void> _validateSession() async {
    final expected = state.user;
    try {
      final fresh = await _service.fetchCurrentUser();
      _serverStatus?.markConnected();
      if (!mounted || !state.isAuthenticated || state.isGuest) return;
      if (expected != null && state.user?.email != expected.email) return;
      await _service.saveUser(fresh);
      if (!mounted) return;
      state = state.copyWith(user: fresh, clearError: true);
    } on AuthException catch (error) {
      if (error.statusCode == null) {
        _serverStatus?.markOffline();
        // Offline: keep the locally valid session so NoteKu stays usable.
        debugPrint('AuthNotifier: validasi sesi dilewati (${error.message})');
        return;
      }
      // An HTTP response means the server is reachable.
      _serverStatus?.markConnected();
      if (error.statusCode != 401) {
        debugPrint('AuthNotifier: validasi sesi dilewati (${error.message})');
        return;
      }
      if (!mounted || !state.isAuthenticated || state.isGuest) return;
      if (expected != null && state.user?.email != expected.email) return;
      await _service.clearLocalSession();
      if (!mounted) return;
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        error: AuthService.sessionExpiredMessage,
      );
    } catch (error) {
      debugPrint('AuthNotifier: validasi sesi gagal ($error)');
    }
  }

  Future<void> login(String email, String password) async {
    state = state.copyWith(clearError: true, loading: true, isGuest: false);
    try {
      final result = await _service.login(email, password);
      _serverStatus?.markConnected();
      if (!mounted) return;
      state = AuthState(
        status: AuthStatus.authenticated,
        user: result.user,
      );
    } on AuthException catch (error) {
      _markFromError(error);
      if (!mounted) return;
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: error.pesan,
      );
    } catch (error) {
      debugPrint('AuthNotifier.login: $error');
      if (!mounted) return;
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
      _serverStatus?.markConnected();
      if (!mounted) return;
      state = AuthState(
        status: AuthStatus.authenticated,
        user: result.user,
      );
    } on AuthException catch (error) {
      _markFromError(error);
      if (!mounted) return;
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: error.pesan,
      );
    } catch (error) {
      debugPrint('AuthNotifier.register: $error');
      if (!mounted) return;
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        error: 'Terjadi kesalahan. Silakan coba lagi.',
      );
    }
  }

  Future<void> logout() async {
    // Swap the UI immediately; local cleanup + server notification follow.
    if (mounted) state = const AuthState(status: AuthStatus.unauthenticated);
    await _service.logout();
  }

  /// Offline/guest mode: opens the dashboard without a token.
  void enterGuest() {
    state = const AuthState(status: AuthStatus.authenticated, isGuest: true);
  }

  /// Updates the account profile. Guests and offline sessions keep the change
  /// locally; a 401 ends the session.
  Future<ProfileSyncResult> updateProfile({
    required String nama,
    required String email,
  }) async {
    final current = state;
    if (!current.isAuthenticated) {
      throw const AuthException(
        AuthService.sessionExpiredMessage,
        statusCode: 401,
      );
    }
    if (current.isGuest) return ProfileSyncResult.guest;

    final trimmedName = nama.trim();
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final updated = await _service.updateProfile(
        nama: trimmedName,
        email: normalizedEmail,
      );
      _serverStatus?.markConnected();
      if (mounted && state.isAuthenticated && !state.isGuest) {
        state = state.copyWith(user: updated, clearError: true);
      }
      return ProfileSyncResult.synced;
    } on AuthException catch (error) {
      _markFromError(error);
      if (error.statusCode == 401) {
        await _service.clearLocalSession();
        if (mounted) {
          state = const AuthState(
            status: AuthStatus.unauthenticated,
            error: AuthService.sessionExpiredMessage,
          );
        }
        rethrow;
      }
      if (error.isOffline) {
        if (mounted && state.isAuthenticated && !state.isGuest) {
          final localUser = AuthUser(
            id: current.user?.id,
            nama: trimmedName,
            email: normalizedEmail,
          );
          await _service.saveUser(localUser);
          if (mounted) state = state.copyWith(user: localUser);
        }
        return ProfileSyncResult.offline;
      }
      rethrow;
    }
  }

  void _markFromError(AuthException error) {
    if (error.statusCode != null) {
      _serverStatus?.markConnected();
    } else if (error.isOffline) {
      _serverStatus?.markOffline();
    }
  }

  void clearError() {
    if (state.error != null) state = state.copyWith(clearError: true);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(
    ref.watch(authServiceProvider),
    serverStatus: ref.watch(serverStatusProvider.notifier),
  ),
);
