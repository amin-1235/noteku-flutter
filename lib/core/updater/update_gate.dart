import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_provider.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../config/remote_config_provider.dart';
import '../constants/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/noteku_logo.dart';

/// Startup gate: refreshes remote config, restores the auth token and then
/// decides between the dashboard ([child]) and [LoginScreen].
///
/// The config check is capped at 3 seconds inside [RemoteConfigService] and
/// every failure is silent (`debugPrint` only), so the app never fails to open
/// when the server is down or the device is offline. No APK is downloaded and
/// no forced-update dialog is shown.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> {
  bool _ready = false;
  Timer? _safetyTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    // Safety net: never leave the splash on screen indefinitely.
    _safetyTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && !_ready) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      // Config sync is hard-capped at 3 seconds (offline/timeout keep local).
      await ref
          .read(remoteConfigProvider.notifier)
          .refresh()
          .timeout(const Duration(seconds: 3), onTimeout: () {
        debugPrint('UpdateGate: refresh config melewati batas 3 detik');
      });
    } catch (error) {
      debugPrint('UpdateGate: refresh config dilewati ($error)');
    }
    if (!mounted) return;

    try {
      // Token check is local (secure storage); cap it so a slow platform
      // channel can never keep the splash up indefinitely.
      await ref
          .read(authProvider.notifier)
          .init()
          .timeout(const Duration(seconds: 2), onTimeout: () {
        debugPrint('UpdateGate: init auth melewati batas 2 detik');
      });
    } catch (error) {
      debugPrint('UpdateGate: init auth dilewati ($error)');
    }
    if (!mounted) return;

    _safetyTimer?.cancel();
    setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const _SplashScreen();
    final auth = ref.watch(authProvider);
    if (auth.status == AuthStatus.authenticated) return widget.child;
    return const LoginScreen();
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final baseTheme = AppTheme.light;
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: AppColors.pastel,
        colorScheme: baseTheme.colorScheme.copyWith(
          primary: AppColors.primary,
        ),
      ),
      child: Scaffold(
        backgroundColor: AppColors.pastel,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NoteKuLogo(size: 92),
              const SizedBox(height: 28),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.6),
              ),
              const SizedBox(height: 14),
              Text(
                'Menyiapkan NoteKu...',
                style: baseTheme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
