import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/config/remote_config_service.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/note_tile.dart';
import '../../../core/widgets/quick_access_card.dart';
import '../../../core/widgets/server_status_badge.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../shared/models/note.dart';
import '../../../shared/providers/app_providers.dart';
import '../../auth/data/auth_provider.dart';
import '../../flashcards/presentation/flashcards_screen.dart';
import '../../materials/presentation/upload_material_screen.dart';
import '../../notes/presentation/note_detail_screen.dart';
import '../../notes/presentation/note_form_screen.dart';
import '../../reminders/presentation/reminders_screen.dart';
import '../../settings/presentation/profile_edit_screen.dart';

/// Dashboard tab: greeting, dynamic 2×2 statistics, quick access shortcuts,
/// the PDF quiz call-to-action, and the three most recent notes.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _selectTab(int index) {
    ref.read(selectedTabProvider.notifier).state = index;
  }

  void _openQuizTab() {
    if (!ref.read(remoteConfigProvider).features.quizFromPdf) {
      _showMessage('Fitur kuis dari PDF sedang dinonaktifkan.');
      return;
    }
    _selectTab(3);
  }

  Future<void> _refresh() async {
    ref.invalidate(dashboardStatsProvider);
    ref.invalidate(recentNotesProvider);
    ref.invalidate(profileProvider);
    ref.invalidate(remindersProvider);
    await ref.read(dashboardStatsProvider.future);
  }

  Future<void> _openNoteForm({Note? note}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => NoteFormScreen(note: note)),
    );
    if (saved == true) {
      _showMessage(
        note == null
            ? 'Catatan baru berhasil disimpan'
            : 'Catatan berhasil diperbarui',
      );
    }
  }

  void _openNoteDetail(Note note) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => NoteDetailScreen(noteId: note.id!)),
    );
  }

  Future<void> _deleteNote(Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus catatan?'),
        content: Text(
          'Catatan “${note.title}” akan dihapus permanen dari perangkat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || note.id == null) return;

    try {
      await ref.read(noteRepositoryProvider).deleteNote(note.id!);
      refreshAfterNoteChange(ref, noteId: note.id);
      _showMessage('Catatan dihapus');
    } catch (error) {
      _showMessage('Gagal menghapus catatan: $error');
    }
  }

  void _openUploadMaterial() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UploadMaterialScreen()),
    );
  }

  void _openNewFlashcard() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const FlashcardsScreen(startWithForm: true),
      ),
    );
  }

  void _openReminders() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RemindersScreen()),
    );
  }

  Future<void> _openProfile() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ProfileEditScreen()),
    );
    if (saved == true) _showMessage('Profil berhasil diperbarui');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remoteConfig = ref.watch(remoteConfigProvider);
    final statsAsync = ref.watch(dashboardStatsProvider);
    final recentAsync = ref.watch(recentNotesProvider);
    final profileAsync = ref.watch(profileProvider);
    final auth = ref.watch(authProvider);
    final showQuizBanner =
        remoteConfig.features.quizFromPdf && remoteConfig.ui.showBanner;

    final stats = statsAsync.valueOrNull;
    final profile = profileAsync.valueOrNull;
    // Signed-in accounts show the server-validated account name; guests use
    // the local on-device profile.
    final authUser = auth.isAuthenticated && !auth.isGuest ? auth.user : null;
    final name = authUser?.nama ?? profile?.nama ?? 'Ain';
    final initial = authUser?.initial ?? profile?.initial ?? 'A';
    final activeReminders = stats?.activeReminders ?? 0;
    final recentNotes = recentAsync.valueOrNull ?? const <Note>[];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
            children: [
              _buildHeader(
                theme,
                initial: initial,
                badgeCount: activeReminders,
              ),
              const SizedBox(height: 10),
              const Align(
                alignment: Alignment.centerLeft,
                child: ServerStatusBadge(),
              ),
              const SizedBox(height: 14),
              _buildGreeting(theme, name, remoteConfig.content.welcomeMessage),
              const SizedBox(height: 22),
              _buildStatsSection(
                theme,
                statsAsync,
                remoteConfig.features.quizFromPdf,
              ),
              const SizedBox(height: 22),
              _buildQuickAccess(theme, remoteConfig),
              if (showQuizBanner) ...[
                const SizedBox(height: 22),
                _buildQuizBanner(theme, remoteConfig.content.bannerText),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Catatan Terbaru',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _selectTab(0),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 34),
                    ),
                    child: const Text('Lihat Semua'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildRecentNotes(theme, recentAsync, recentNotes),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    ThemeData theme, {
    required String initial,
    required int badgeCount,
  }) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.primary, AppColors.pink],
            ),
          ),
          child: const Icon(
            Icons.menu_book_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: 9),
        Text(
          'NoteKu',
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: theme.colorScheme.primary,
          ),
        ),
        const Spacer(),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Pengingat belajar',
              onPressed: _openReminders,
              icon: const Icon(Icons.notifications_none_rounded, size: 26),
            ),
            if (badgeCount > 0)
              Positioned(
                top: 3,
                right: 3,
                child: IgnorePointer(
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 17, minHeight: 17),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.red,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: theme.scaffoldBackgroundColor,
                        width: 1.6,
                      ),
                    ),
                    child: Text(
                      badgeCount > 9 ? '9+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 2),
        PopupMenuButton<int>(
          tooltip: 'Menu profil',
          offset: const Offset(0, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          onSelected: (value) {
            if (value == 1) _openProfile();
            if (value == 2) _openReminders();
            if (value == 3) _selectTab(4);
          },
          itemBuilder: (context) => const [
            PopupMenuItem<int>(
              value: 1,
              child: Row(
                children: [
                  Icon(Icons.person_outline_rounded, size: 19),
                  SizedBox(width: 10),
                  Text('Ubah Profil'),
                ],
              ),
            ),
            PopupMenuItem<int>(
              value: 2,
              child: Row(
                children: [
                  Icon(Icons.alarm_outlined, size: 19),
                  SizedBox(width: 10),
                  Text('Pengingat Belajar'),
                ],
              ),
            ),
            PopupMenuItem<int>(
              value: 3,
              child: Row(
                children: [
                  Icon(Icons.settings_outlined, size: 19),
                  SizedBox(width: 10),
                  Text('Pengaturan'),
                ],
              ),
            ),
          ],
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, AppColors.pink],
              ),
            ),
            child: Text(
              initial,
              style: theme.textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGreeting(ThemeData theme, String name, String welcomeMessage) {
    final subtitle = welcomeMessage.trim().isNotEmpty
        ? welcomeMessage.trim()
        : 'Siap belajar hari ini?';
    return Container(
      padding: const EdgeInsets.all(18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, Color(0xFF9F67FF)],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.26),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -34,
            top: -42,
            child: Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.09),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            right: 34,
            bottom: -58,
            child: Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Halo, $name! 👋',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              DateFormatter.formatFull(DateTime.now()),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(19),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: const Icon(
                  Icons.auto_stories_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsSection(
    ThemeData theme,
    AsyncValue<DashboardStats> statsAsync,
    bool quizEnabled,
  ) {
    final stats = statsAsync.valueOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Ringkasan Belajar',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (statsAsync.isLoading && stats == null)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Text(
                'Diperbarui otomatis',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11.5,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.15,
          children: stats == null
              ? const [
                  StatCardSkeleton(color: AppColors.primary),
                  StatCardSkeleton(color: AppColors.blue),
                  StatCardSkeleton(color: AppColors.green),
                  StatCardSkeleton(color: AppColors.orange),
                ]
              : [
                  StatCard(
                    icon: Icons.description_outlined,
                    label: 'Total Catatan',
                    value: '${stats.totalNotes}',
                    color: AppColors.primary,
                    onTap: () => _selectTab(1),
                  ),
                  StatCard(
                    icon: Icons.menu_book_rounded,
                    label: 'Mata Kuliah',
                    value: '${stats.totalCourses}',
                    color: AppColors.blue,
                    onTap: () => _selectTab(2),
                  ),
                  if (quizEnabled)
                    StatCard(
                      icon: Icons.quiz_rounded,
                      label: 'Kuis Tersedia',
                      value: '${stats.totalQuizzes}',
                      color: AppColors.green,
                      onTap: _openQuizTab,
                    ),
                  StatCard(
                    icon: Icons.notifications_active_rounded,
                    label: 'Pengingat Aktif',
                    value: '${stats.activeReminders}',
                    color: AppColors.orange,
                    onTap: _openReminders,
                  ),
                ],
        ),
      ],
    );
  }

  Widget _buildQuickAccess(ThemeData theme, RemoteConfig config) {
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Akses Cepat', style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.lavender,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: QuickAccessCard(
                  icon: Icons.note_add_outlined,
                  label: 'Tambah Catatan',
                  color: AppColors.primary,
                  onTap: () => _openNoteForm(),
                ),
              ),
              Expanded(
                child: QuickAccessCard(
                  icon: Icons.upload_file_rounded,
                  label: 'Upload Materi',
                  color: AppColors.blue,
                  onTap: _openUploadMaterial,
                ),
              ),
              Expanded(
                child: QuickAccessCard(
                  icon: Icons.style_rounded,
                  label: 'Buat Flashcard',
                  color: AppColors.pink,
                  onTap: _openNewFlashcard,
                ),
              ),
              // Tombol kuis mengikuti feature flag `features.quizFromPdf`
              // dari config server (bisa hilang tanpa mengganti APK).
              if (config.features.quizFromPdf)
                Expanded(
                  child: QuickAccessCard(
                    icon: Icons.quiz_outlined,
                    label: 'Mulai Kuis',
                    color: AppColors.green,
                    onTap: _openQuizTab,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuizBanner(ThemeData theme, String bannerText) {
    final isDark = theme.brightness == Brightness.dark;
    const description = 'Ubah teks PDF materi jadi soal pilihan ganda dengan '
        'AI, atau tetap buat kuis offline di perangkat.';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.accent.withValues(alpha: isDark ? 0.32 : 0.45),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.accent.withValues(alpha: isDark ? 0.2 : 0.26),
            AppColors.pink.withValues(alpha: isDark ? 0.16 : 0.1),
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.accent, AppColors.pink],
                  ),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bannerText,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _openUploadMaterial,
              icon: const Icon(Icons.rocket_launch_rounded, size: 18),
              label: const Text('Coba Sekarang'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentNotes(
    ThemeData theme,
    AsyncValue<List<Note>> recentAsync,
    List<Note> notes,
  ) {
    if (recentAsync.isLoading && notes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (recentAsync.hasError && notes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 34,
              color: AppColors.primaryLight,
            ),
            const SizedBox(height: 8),
            Text(
              'Gagal memuat catatan terbaru',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text(
              '${recentAsync.error}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => ref.invalidate(recentNotesProvider),
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }
    if (notes.isEmpty) {
      final isDark = theme.brightness == Brightness.dark;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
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
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.edit_note_rounded,
                size: 30,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Belum ada catatan',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 5),
            Text(
              'Tulis rangkuman materi pertamamu agar mudah dibaca ulang '
              'kapan pun.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => _openNoteForm(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Tambah Catatan'),
            ),
          ],
        ),
      );
    }

    final recent = notes.take(3).toList(growable: false);
    return Column(
      children: [
        for (var i = 0; i < recent.length; i++) ...[
          NoteTile(
            note: recent[i],
            onTap: () => _openNoteDetail(recent[i]),
            onEdit: () => _openNoteForm(note: recent[i]),
            onDelete: () => _deleteNote(recent[i]),
          ),
          if (i != recent.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}
