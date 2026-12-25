import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/providers/app_providers.dart';

/// Manage the optional 4-digit app lock PIN.
class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  Future<void> _enable() async {
    final pin = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NewPinDialog(
        title: 'Aktifkan Kunci Aplikasi',
        message: 'Buat PIN 4 digit. Kamu akan diminta memasukkan PIN ini '
            'setiap kali NoteKu dibuka kembali.',
        confirmLabel: 'Aktifkan',
      ),
    );
    if (pin == null || !mounted) return;
    await ref.read(appSettingsProvider.notifier).enableAppLock(pin);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kunci aplikasi diaktifkan')),
    );
  }

  Future<void> _change() async {
    final notifier = ref.read(appSettingsProvider.notifier);
    final verified = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _VerifyPinDialog(
        title: 'Verifikasi PIN Lama',
        message: 'Masukkan PIN yang sedang aktif untuk melanjutkan.',
        confirmLabel: 'Verifikasi',
        verifier: notifier.verifyAppLockPin,
      ),
    );
    if (verified != true || !mounted) return;

    final pin = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NewPinDialog(
        title: 'Ubah PIN',
        message: 'Buat PIN baru 4 digit lalu ulangi untuk memastikan.',
        confirmLabel: 'Simpan PIN',
      ),
    );
    if (pin == null || !mounted) return;
    await notifier.changeAppLockPin(pin);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PIN aplikasi berhasil diubah')),
    );
  }

  Future<void> _disable() async {
    final notifier = ref.read(appSettingsProvider.notifier);
    final verified = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _VerifyPinDialog(
        title: 'Nonaktifkan Kunci Aplikasi',
        message: 'Masukkan PIN saat ini untuk mematikan kunci aplikasi.',
        confirmLabel: 'Nonaktifkan',
        destructive: true,
        verifier: notifier.verifyAppLockPin,
      ),
    );
    if (verified != true || !mounted) return;
    await notifier.disableAppLock();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kunci aplikasi dinonaktifkan')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final enabled = ref.watch(
      appSettingsProvider.select((settings) => settings.appLockEnabled),
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Keamanan'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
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
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isDark ? 0.3 : 0.14,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      enabled
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      color: theme.colorScheme.primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    enabled
                        ? 'Kunci Aplikasi Aktif'
                        : 'Lindungi Catatanmu',
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Saat aktif, NoteKu meminta PIN 4 digit setiap kali '
                    'aplikasi dibuka kembali dari latar belakang. Semua data '
                    'tetap tersimpan lokal di perangkat.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppColors.lavender,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: AppColors.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kunci Aplikasi',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          enabled
                              ? 'Aktif — PIN diminta saat aplikasi dibuka lagi'
                              : 'Nonaktif — siapa pun bisa membuka NoteKu',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: enabled,
                    onChanged: (value) {
                      if (value) {
                        _enable();
                      } else {
                        _disable();
                      }
                    },
                  ),
                ],
              ),
            ),
            if (enabled) ...[
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : AppColors.lavender,
                  ),
                ),
                child: Column(
                  children: [
                    _SecurityActionTile(
                      icon: Icons.pin_outlined,
                      color: AppColors.primary,
                      title: 'Ubah PIN',
                      subtitle: 'Ganti PIN 4 digit yang sedang aktif',
                      onTap: _change,
                    ),
                    Divider(
                      height: 1,
                      indent: 64,
                      endIndent: 14,
                      color: theme.colorScheme.outlineVariant,
                    ),
                    _SecurityActionTile(
                      icon: Icons.lock_open_rounded,
                      color: AppColors.red,
                      title: 'Nonaktifkan Kunci',
                      subtitle: 'Matikan permintaan PIN saat membuka aplikasi',
                      titleColor: AppColors.red,
                      onTap: _disable,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(
                  alpha: isDark ? 0.16 : 0.08,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.blue,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'PIN disimpan sebagai hash SHA-256 di perangkat, bukan '
                      'teks asli. Jika PIN lupa, hapus data aplikasi NoteKu '
                      'untuk mengatur ulang (data lokal akan hilang).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecurityActionTile extends StatelessWidget {
  const _SecurityActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.titleColor,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14.5,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewPinDialog extends StatefulWidget {
  const _NewPinDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  State<_NewPinDialog> createState() => _NewPinDialogState();
}

class _NewPinDialogState extends State<_NewPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pinController.text;
    if (pin.length != 4) {
      setState(() => _error = 'PIN harus terdiri dari 4 angka');
      return;
    }
    if (pin != _confirmController.text) {
      setState(() => _error = 'Ulangi PIN baru dengan benar');
      return;
    }
    Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pinController,
              autofocus: true,
              obscureText: true,
              obscuringCharacter: '•',
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                letterSpacing: 10,
                fontWeight: FontWeight.w800,
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'PIN baru',
                counterText: '',
                prefixIcon: Icon(Icons.pin_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmController,
              obscureText: true,
              obscuringCharacter: '•',
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                letterSpacing: 10,
                fontWeight: FontWeight.w800,
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Ulangi PIN baru',
                counterText: '',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _VerifyPinDialog extends StatefulWidget {
  const _VerifyPinDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.verifier,
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final bool Function(String pin) verifier;
  final bool destructive;

  @override
  State<_VerifyPinDialog> createState() => _VerifyPinDialogState();
}

class _VerifyPinDialogState extends State<_VerifyPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pinController.text;
    if (pin.length != 4) {
      setState(() => _error = 'PIN harus terdiri dari 4 angka');
      return;
    }
    if (!widget.verifier(pin)) {
      setState(() => _error = 'PIN tidak sesuai. Coba lagi.');
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pinController,
            autofocus: true,
            obscureText: true,
            obscuringCharacter: '•',
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 10,
              fontWeight: FontWeight.w800,
            ),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'PIN saat ini',
              counterText: '',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(backgroundColor: AppColors.red)
              : null,
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
