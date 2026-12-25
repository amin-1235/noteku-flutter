import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/noteku_logo.dart';
import '../../../core/widgets/server_status_badge.dart';
import '../data/auth_provider.dart';
import 'register_screen.dart';

/// Login page with the pastel purple NoteKu identity.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _clearError() {
    if (ref.read(authProvider).error != null) {
      ref.read(authProvider.notifier).clearError();
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    // On success the auth state becomes `authenticated`; the root
    // `UpdateGate` reacts to that state and swaps this screen for `MainShell`.
    await ref.read(authProvider.notifier).login(
          _emailController.text.trim().toLowerCase(),
          _passwordController.text,
        );
    if (!mounted) return;
    setState(() => _submitting = false);
  }

  void _continueAsGuest() {
    if (_submitting) return;
    // Guest mode authenticates the session locally; `UpdateGate` swaps to the
    // dashboard without needing network or a persisted token.
    ref.read(authProvider.notifier).enterGuest();
  }

  void _openRegister() {
    _clearError();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = ref.watch(authProvider.select((state) => state.error));
    final baseTheme = AppTheme.light;

    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: AppColors.pastel,
        colorScheme: baseTheme.colorScheme.copyWith(
          primary: AppColors.primary,
          surface: Colors.white,
        ),
      ),
      child: Scaffold(
        backgroundColor: AppColors.pastel,
        body: Stack(
          children: [
            Positioned(
              top: -90,
              right: -70,
              child: _PastelBlob(
                size: 230,
                color: AppColors.primary.withValues(alpha: 0.10),
              ),
            ),
            Positioned(
              bottom: -100,
              left: -80,
              child: _PastelBlob(
                size: 240,
                color: AppColors.pink.withValues(alpha: 0.08),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: NoteKuLogo(size: 78),
                          ),
                          const SizedBox(height: 12),
                          const Center(child: ServerStatusBadge()),
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: AppColors.lavender,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.08,
                                  ),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Masuk ke NoteKu',
                                  textAlign: TextAlign.center,
                                  style: baseTheme.textTheme.headlineSmall
                                      ?.copyWith(
                                    color: AppColors.textDark,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Kelola catatan kuliahmu dengan rapi',
                                  textAlign: TextAlign.center,
                                  style:
                                      baseTheme.textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 22),
                                TextFormField(
                                  controller: _emailController,
                                  enabled: !_submitting,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  autofillHints: const [AutofillHints.email],
                                  style: const TextStyle(
                                    color: AppColors.textDark,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'Email',
                                    hintText: 'nama@kampus.ac.id',
                                    prefixIcon: Icon(
                                      Icons.mail_outline_rounded,
                                    ),
                                  ),
                                  onChanged: (_) => _clearError(),
                                  validator: (value) {
                                    final email = (value ?? '').trim();
                                    if (email.isEmpty) {
                                      return 'Email wajib diisi';
                                    }
                                    if (email.length > 254) {
                                      return 'Email terlalu panjang';
                                    }
                                    if (!_emailPattern.hasMatch(email)) {
                                      return 'Format email tidak valid';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _passwordController,
                                  enabled: !_submitting,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  style: const TextStyle(
                                    color: AppColors.textDark,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                    ),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'Tampilkan password'
                                          : 'Sembunyikan password',
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                  onChanged: (_) => _clearError(),
                                  onFieldSubmitted: (_) => _submit(),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Password wajib diisi';
                                    }
                                    return null;
                                  },
                                ),
                                if (error != null) ...[
                                  const SizedBox(height: 14),
                                  _ErrorBanner(message: error),
                                ],
                                const SizedBox(height: 20),
                                SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: FilledButton(
                                    onPressed: _submitting ? null : _submit,
                                    child: _submitting
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.4,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Text('Masuk'),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: _submitting ? null : _openRegister,
                                  child: const Text(
                                    'Belum punya akun? Daftar',
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    const Expanded(child: Divider()),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      child: Text(
                                        'atau',
                                        style: baseTheme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                    const Expanded(child: Divider()),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: OutlinedButton.icon(
                                    onPressed:
                                        _submitting ? null : _continueAsGuest,
                                    icon: const Icon(
                                      Icons.cloud_off_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Masuk sebagai Tamu (Offline)',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Catatanmu tersimpan lokal di perangkat. '
                            'Tetap bisa belajar tanpa internet.',
                            textAlign: TextAlign.center,
                            style: baseTheme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              size: 18,
              color: AppColors.red,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PastelBlob extends StatelessWidget {
  const _PastelBlob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
