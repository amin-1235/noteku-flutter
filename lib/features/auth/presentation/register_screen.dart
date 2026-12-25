import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/noteku_logo.dart';
import '../data/auth_provider.dart';

/// Registration page: creates an account, logs in automatically and opens the
/// dashboard.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _namaController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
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
    await ref.read(authProvider.notifier).register(
          _namaController.text.trim(),
          _emailController.text.trim().toLowerCase(),
          _passwordController.text,
        );
    // Registration logs in automatically (`status == authenticated`). Return
    // to the root route so `UpdateGate` can reveal `MainShell`.
    if (!mounted) return;
    final loggedIn = ref.read(authProvider).status == AuthStatus.authenticated;
    setState(() => _submitting = false);
    if (loggedIn) {
      _clearError();
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _backToLogin() {
    _clearError();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final error = ref.watch(authProvider.select((state) => state.error));
    final baseTheme = AppTheme.light;

    return PopScope(
      canPop: !_submitting,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) ref.read(authProvider.notifier).clearError();
      },
      child: Theme(
        data: baseTheme.copyWith(
          scaffoldBackgroundColor: AppColors.pastel,
          colorScheme: baseTheme.colorScheme.copyWith(
            primary: AppColors.primary,
            surface: Colors.white,
          ),
        ),
        child: Scaffold(
          backgroundColor: AppColors.pastel,
          appBar: AppBar(
            backgroundColor: AppColors.pastel,
            foregroundColor: AppColors.textDark,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              tooltip: 'Kembali',
              onPressed: _submitting ? null : _backToLogin,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(
                          child: NoteKuLogo(size: 64),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: AppColors.lavender),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    AppColors.primary.withValues(alpha: 0.08),
                                blurRadius: 30,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Buat Akun NoteKu',
                                textAlign: TextAlign.center,
                                style:
                                    baseTheme.textTheme.headlineSmall?.copyWith(
                                  color: AppColors.textDark,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Daftar agar catatan kuliahmu tetap rapi di perangkat ini',
                                textAlign: TextAlign.center,
                                style: baseTheme.textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textMuted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 22),
                              TextFormField(
                                controller: _namaController,
                                enabled: !_submitting,
                                textInputAction: TextInputAction.next,
                                textCapitalization: TextCapitalization.words,
                                autofillHints: const [AutofillHints.name],
                                style:
                                    const TextStyle(color: AppColors.textDark),
                                decoration: const InputDecoration(
                                  labelText: 'Nama',
                                  hintText: 'Nama lengkap',
                                  prefixIcon:
                                      Icon(Icons.person_outline_rounded),
                                ),
                                onChanged: (_) => _clearError(),
                                validator: (value) {
                                  final nama = (value ?? '').trim();
                                  if (nama.isEmpty) {
                                    return 'Nama wajib diisi';
                                  }
                                  if (nama.length > 80) {
                                    return 'Nama maksimal 80 karakter';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _emailController,
                                enabled: !_submitting,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autocorrect: false,
                                autofillHints: const [AutofillHints.email],
                                style:
                                    const TextStyle(color: AppColors.textDark),
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                  hintText: 'nama@kampus.ac.id',
                                  prefixIcon: Icon(Icons.mail_outline_rounded),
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
                                textInputAction: TextInputAction.next,
                                autofillHints: const [
                                  AutofillHints.newPassword
                                ],
                                style:
                                    const TextStyle(color: AppColors.textDark),
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  hintText: 'Minimal 6 karakter',
                                  prefixIcon: const Icon(
                                    Icons.lock_outline_rounded,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Tampilkan password'
                                        : 'Sembunyikan password',
                                    onPressed: () => setState(
                                      () =>
                                          _obscurePassword = !_obscurePassword,
                                    ),
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                onChanged: (_) => _clearError(),
                                validator: (value) {
                                  final password = value ?? '';
                                  if (password.isEmpty) {
                                    return 'Password wajib diisi';
                                  }
                                  if (password.length < 6) {
                                    return 'Password minimal 6 karakter';
                                  }
                                  if (password.length > 128) {
                                    return 'Password maksimal 128 karakter';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _confirmController,
                                enabled: !_submitting,
                                obscureText: _obscureConfirm,
                                textInputAction: TextInputAction.done,
                                style:
                                    const TextStyle(color: AppColors.textDark),
                                decoration: InputDecoration(
                                  labelText: 'Konfirmasi Password',
                                  prefixIcon: const Icon(
                                    Icons.lock_reset_rounded,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _obscureConfirm
                                        ? 'Tampilkan password'
                                        : 'Sembunyikan password',
                                    onPressed: () => setState(
                                      () => _obscureConfirm = !_obscureConfirm,
                                    ),
                                    icon: Icon(
                                      _obscureConfirm
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                onChanged: (_) => _clearError(),
                                onFieldSubmitted: (_) => _submit(),
                                validator: (value) {
                                  if ((value ?? '').isEmpty) {
                                    return 'Konfirmasi password wajib diisi';
                                  }
                                  if (value != _passwordController.text) {
                                    return 'Konfirmasi password tidak sama';
                                  }
                                  return null;
                                },
                              ),
                              if (error != null) ...[
                                const SizedBox(height: 14),
                                _RegisterErrorBanner(message: error),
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
                                      : const Text('Daftar'),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _submitting ? null : _backToLogin,
                                child: const Text('Sudah punya akun? Masuk'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterErrorBanner extends StatelessWidget {
  const _RegisterErrorBanner({required this.message});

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
