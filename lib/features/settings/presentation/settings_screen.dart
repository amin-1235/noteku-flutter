import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_info.dart';
import '../../../core/updater/update_service.dart';
import '../../../core/widgets/server_status_badge.dart';
import '../../../shared/providers/app_providers.dart';
import '../../auth/data/auth_provider.dart';
import '../../flashcards/presentation/flashcards_screen.dart';
import '../../materials/presentation/upload_material_screen.dart';
import '../../reminders/data/reminder_dao.dart';
import '../../reminders/presentation/reminders_screen.dart';
import 'profile_edit_screen.dart';
import 'security_screen.dart';

/// Settings tab: profile, theme, notifications, language, security, study
/// tools, and app info.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _editProfile() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ProfileEditScreen()),
    );
    if (saved == true) _showMessage('Profil berhasil diperbarui');
  }

  Future<void> _pickTheme(ThemeMode current) async {
    final selected = await showDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        Widget option(
          ThemeMode mode,
          IconData icon,
          String title,
          String subtitle,
        ) {
          return _ChoiceOption(
            icon: icon,
            title: title,
            subtitle: subtitle,
            selected: current == mode,
            onTap: () => Navigator.of(dialogContext).pop(mode),
          );
        }

        return AlertDialog(
          title: const Text('Tema Aplikasi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                option(
                  ThemeMode.light,
                  Icons.light_mode_rounded,
                  'Terang',
                  'Tampilan cerah dengan latar putih lembut',
                ),
                const SizedBox(height: 8),
                option(
                  ThemeMode.dark,
                  Icons.dark_mode_rounded,
                  'Gelap',
                  'Nyaman di mata saat belajar malam',
                ),
                const SizedBox(height: 8),
                option(
                  ThemeMode.system,
                  Icons.brightness_auto_rounded,
                  'Otomatis',
                  'Ikuti pengaturan tema perangkat',
                ),
                const SizedBox(height: 10),
                Text(
                  'Tema tersimpan otomatis di perangkat.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
    if (selected != null && mounted) {
      await ref.read(appSettingsProvider.notifier).setThemeMode(selected);
    }
  }

  Future<void> _pickLanguage(String current) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: const Text('Bahasa'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ChoiceOption(
                icon: Icons.translate_rounded,
                title: 'Bahasa Indonesia',
                subtitle: 'Preferensi bahasa utama',
                selected: current == 'id',
                onTap: () => Navigator.of(dialogContext).pop('id'),
              ),
              const SizedBox(height: 8),
              _ChoiceOption(
                icon: Icons.language_rounded,
                title: 'English',
                subtitle: 'Simpan preferensi bahasa Inggris',
                selected: current == 'en',
                onTap: () => Navigator.of(dialogContext).pop('en'),
              ),
              const SizedBox(height: 10),
              Text(
                'Pilihan bahasa disimpan sebagai preferensi lokal.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
    if (selected != null && mounted) {
      await ref.read(appSettingsProvider.notifier).setLanguage(selected);
      _showMessage(
        selected == 'en'
            ? 'Preferensi bahasa disimpan: English'
            : 'Preferensi bahasa disimpan: Bahasa Indonesia',
      );
    }
  }

  Future<void> _toggleNotifications(bool enable) async {
    final notifier = ref.read(appSettingsProvider.notifier);
    try {
      if (enable) {
        final granted =
            await ReminderNotificationService.instance.requestPermission();
        if (!mounted) return;
        if (!granted) {
          _showMessage(
            'Izin notifikasi ditolak. Aktifkan lewat pengaturan sistem agar '
            'pengingat bisa muncul.',
          );
          return;
        }
        await notifier.setNotificationsEnabled(true);
        final active = await ref.read(reminderDaoProvider).getActive();
        await ReminderNotificationService.instance.rescheduleAll(active);
        _showMessage('Notifikasi pengingat diaktifkan');
      } else {
        await notifier.setNotificationsEnabled(false);
        await ReminderNotificationService.instance.cancelAll();
        _showMessage('Notifikasi pengingat dimatikan');
      }
    } catch (error) {
      if (!mounted) return;
      if (!enable) {
        await notifier.setNotificationsEnabled(true);
      }
      _showMessage('Gagal mengubah pengaturan notifikasi: $error');
    }
  }

  void _openSecurity() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SecurityScreen()),
    );
  }

  void _openReminders() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RemindersScreen()),
    );
  }

  void _openFlashcards() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const FlashcardsScreen()),
    );
  }

  void _openMaterials() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UploadMaterialScreen()),
    );
  }

  /// Confirms and clears the session; `UpdateGate` then shows LoginScreen.
  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari NoteKu?'),
        content: const Text(
          'Token sesi di perangkat ini akan dihapus. Catatan dan materi tetap '
          'tersimpan, dan kamu bisa masuk lagi kapan saja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // Clearing the auth state makes the root `UpdateGate` swap `MainShell`
    // for `LoginScreen`; no manual navigation is needed.
    await ref.read(authProvider.notifier).logout();
  }

  Future<void> _showAbout() async {
    final releaseNotes =
        ref.read(remoteConfigProvider).content.releaseNotes.trim();
    var versionName = AppInfo.versionName;
    var versionCode = AppInfo.versionCode;
    try {
      final info = await UpdateService.instance.currentVersionInfo();
      versionName = info.versionName;
      versionCode = info.versionCode;
    } catch (_) {
      // Fall back to pubspec version when the platform channel is unavailable.
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          icon: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, AppColors.pink],
              ),
            ),
            child: const Icon(
              Icons.menu_book_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),
          title: const Text('NoteKu'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text(
                    'Versi $versionName (build $versionCode)',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Teman belajar offline-first untuk mahasiswa: catat materi, '
                  'ubah PDF jadi kuis pilihan ganda, review flashcard, dan '
                  'jaga jadwal belajar dengan pengingat lokal.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                const _FeatureLine('Semua data tersimpan lokal di perangkat'),
                const _FeatureLine('Kuis dari PDF diproses tanpa internet'),
                const _FeatureLine(
                    'Pengingat belajar berbasis notifikasi lokal'),
                const _FeatureLine(
                  'Pembaruan aplikasi mandiri lewat server HTTPS tepercaya',
                ),
                if (releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(
                        alpha:
                            theme.brightness == Brightness.dark ? 0.18 : 0.07,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Catatan rilis server',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          releaseNotes,
                          style:
                              theme.textTheme.bodySmall?.copyWith(height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(appSettingsProvider);
    final authState = ref.watch(authProvider);
    final profileAsync = ref.watch(profileProvider);
    final user = profileAsync.valueOrNull;
    // Signed-in accounts show the server account; guests keep the local
    // profile so offline mode still works.
    final authUser =
        authState.isAuthenticated && !authState.isGuest ? authState.user : null;
    final name = authUser?.nama ?? user?.nama ?? 'Ain';
    final email = authUser?.email ?? user?.email ?? 'ain@gmail.com';
    final initial = authUser?.initial ?? user?.initial ?? 'A';
    final profileLoading = profileAsync.isLoading && !profileAsync.hasValue;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
          children: [
            Text('Pengaturan', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Atur tampilan, notifikasi, dan keamanan NoteKu.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: ServerStatusBadge(),
            ),
            const SizedBox(height: 18),
            _buildProfileCard(theme, name, email, initial, profileLoading),
            _sectionLabel(theme, 'Preferensi'),
            _card(
              theme,
              [
                _SettingsTile(
                  icon: Icons.palette_outlined,
                  color: AppColors.primary,
                  title: 'Tema',
                  subtitle: settings.themeLabel,
                  onTap: () => _pickTheme(settings.themeMode),
                ),
                _SettingsTile(
                  icon: Icons.notifications_outlined,
                  color: AppColors.orange,
                  title: 'Notifikasi',
                  subtitle: settings.notificationsEnabled
                      ? 'Pengingat belajar aktif'
                      : 'Nonaktif — pengingat tidak akan muncul',
                  trailing: Switch(
                    value: settings.notificationsEnabled,
                    onChanged: _toggleNotifications,
                  ),
                ),
                _SettingsTile(
                  icon: Icons.translate_rounded,
                  color: AppColors.blue,
                  title: 'Bahasa',
                  subtitle: settings.languageLabel,
                  onTap: () => _pickLanguage(settings.language),
                ),
                _SettingsTile(
                  icon: Icons.shield_outlined,
                  color: AppColors.green,
                  title: 'Keamanan',
                  subtitle: settings.appLockEnabled
                      ? 'Kunci aplikasi aktif (PIN 4 digit)'
                      : 'Kunci aplikasi nonaktif',
                  onTap: _openSecurity,
                ),
              ],
            ),
            _sectionLabel(theme, 'Belajar'),
            _card(
              theme,
              [
                _SettingsTile(
                  icon: Icons.alarm_outlined,
                  color: AppColors.pink,
                  title: 'Pengingat Belajar',
                  subtitle: 'Atur jadwal dan notifikasi belajar',
                  onTap: _openReminders,
                ),
                _SettingsTile(
                  icon: Icons.style_outlined,
                  color: AppColors.primary,
                  title: 'Flashcard',
                  subtitle: 'Kelola kartu manual atau buat dengan AI',
                  onTap: _openFlashcards,
                ),
                _SettingsTile(
                  icon: Icons.picture_as_pdf_outlined,
                  color: AppColors.red,
                  title: 'Materi PDF',
                  subtitle: 'Upload dan kelola materi kuliah',
                  onTap: _openMaterials,
                ),
              ],
            ),
            _sectionLabel(theme, 'Akun'),
            _card(
              theme,
              [
                _SettingsTile(
                  icon: authState.isGuest
                      ? Icons.wifi_off_rounded
                      : Icons.account_circle_outlined,
                  color: AppColors.primary,
                  title: authState.isGuest
                      ? 'Mode Tamu (Offline)'
                      : (authState.user?.nama ?? 'Pengguna NoteKu'),
                  subtitle: authState.isGuest
                      ? 'Sesi tamu tidak tersimpan setelah aplikasi ditutup'
                      : (authState.user?.email ??
                          'Sesi login tersimpan aman di perangkat'),
                  trailing: const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _logout,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.red,
                  side: BorderSide(
                    color: AppColors.red.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.logout_rounded, size: 19),
                label: const Text('Keluar'),
              ),
            ),
            _sectionLabel(theme, 'Tentang'),
            _card(
              theme,
              [
                _SettingsTile(
                  icon: Icons.info_outline_rounded,
                  color: AppColors.teal,
                  title: 'Tentang NoteKu',
                  subtitle: 'Versi ${AppInfo.versionName} • Offline-first',
                  onTap: _showAbout,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Center(
              child: Column(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Data tersimpan lokal di perangkatmu',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'NoteKu v${AppInfo.versionName}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.75,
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

  Widget _buildProfileCard(
    ThemeData theme,
    String name,
    String email,
    String initial,
    bool loading,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.12),
            theme.colorScheme.surface,
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.pink],
                  ),
                ),
                child: loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        initial,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.verified_user_rounded,
                            size: 12,
                            color: AppColors.green,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Profil lokal',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.green,
                              fontWeight: FontWeight.w800,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _editProfile,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Ubah Profil'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 9),
      child: Text(
        label.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
          fontSize: 11.5,
        ),
      ),
    );
  }

  Widget _card(ThemeData theme, List<Widget> children) {
    final isDark = theme.brightness == Brightness.dark;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(
          Divider(
            height: 1,
            indent: 64,
            endIndent: 14,
            color: theme.colorScheme.outlineVariant,
          ),
        );
      }
      items.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.lavender,
        ),
      ),
      child: Column(children: items),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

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
                      style:
                          theme.textTheme.titleSmall?.copyWith(fontSize: 14.5),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ] else ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                  size: 22,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceOption extends StatelessWidget {
  const _ChoiceOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    return Material(
      color: selected
          ? primary.withValues(alpha: isDark ? 0.24 : 0.09)
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected
              ? primary.withValues(alpha: 0.55)
              : theme.colorScheme.outlineVariant,
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.26 : 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: primary, size: 19),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected
                    ? primary
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                size: 21,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  const _FeatureLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.check_circle_rounded,
              color: AppColors.green,
              size: 16,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
