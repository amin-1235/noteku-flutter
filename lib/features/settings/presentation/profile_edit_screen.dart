import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/providers/app_providers.dart';
import '../../auth/data/auth_provider.dart';
import '../../auth/data/auth_service.dart';

/// Edit the local profile (name and email). Pops with `true` after saving.
class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  String? _nameError;
  String? _emailError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authProvider);
    final authUser = auth.isAuthenticated && !auth.isGuest ? auth.user : null;
    final user = ref.read(profileProvider).valueOrNull;
    _nameController =
        TextEditingController(text: authUser?.nama ?? user?.nama ?? 'Ain');
    _emailController = TextEditingController(
      text: authUser?.email ?? user?.email ?? 'ain@gmail.com',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String get _previewInitial {
    final name = _nameController.text.trim();
    if (name.isEmpty) return '?';
    return name.substring(0, 1).toUpperCase();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final emailValid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);

    setState(() {
      _nameError = name.isEmpty ? 'Nama wajib diisi' : null;
      _emailError = email.isEmpty
          ? 'Email wajib diisi'
          : !emailValid
              ? 'Format email belum benar'
              : null;
    });
    if (name.isEmpty || !emailValid) return;

    setState(() => _saving = true);
    final auth = ref.read(authProvider);
    try {
      // Signed-in accounts are updated on the server first. Guests and
      // offline sessions keep the edit locally.
      if (auth.isAuthenticated && !auth.isGuest) {
        try {
          await ref.read(authProvider.notifier).updateProfile(
                nama: name,
                email: email,
              );
        } on AuthException catch (error) {
          if (!mounted) return;
          if (error.statusCode == 401) {
            setState(() => _saving = false);
            // Root UpdateGate swaps to LoginScreen; close this pushed route.
            Navigator.of(context).popUntil((route) => route.isFirst);
            return;
          }
          setState(() {
            _saving = false;
            if (error.statusCode == 409) _emailError = error.pesan;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.pesan)),
          );
          return;
        }
      }

      await ref.read(databaseHelperProvider).updateUser(
            nama: name,
            email: email,
            avatar: name.substring(0, 1).toUpperCase(),
          );
      refreshAfterProfileChange(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan profil: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: const Text('Ubah Profil'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.12),
                      theme.colorScheme.surface,
                    ],
                  ),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.primary, AppColors.primaryLight],
                        ),
                      ),
                      child: Text(
                        _previewInitial,
                        style: theme.textTheme.headlineLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Foto profil memakai inisial namamu',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: 50,
                decoration: InputDecoration(
                  labelText: 'Nama Lengkap',
                  hintText: 'Contoh: Ain',
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  errorText: _nameError,
                  counterText: '',
                ),
                onChanged: (_) {
                  setState(() {
                    if (_nameError != null) _nameError = null;
                  });
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: 'Email',
                  hintText: 'nama@email.com',
                  prefixIcon: const Icon(Icons.mail_outline_rounded),
                  errorText: _emailError,
                  counterText: '',
                ),
                onChanged: (_) {
                  if (_emailError != null) setState(() => _emailError = null);
                },
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Profil akun disinkronkan ke server saat online. '
                      'Data belajar tetap tersimpan lokal di perangkat ini.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              : const Icon(Icons.check_rounded),
          label: Text(_saving ? 'Menyimpan...' : 'Simpan Perubahan'),
        ),
      ),
    );
  }
}
