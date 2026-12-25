import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../shared/models/quiz.dart';
import '../../../shared/providers/app_providers.dart';
import '../../materials/presentation/upload_material_screen.dart';
import 'quiz_play_screen.dart';

/// Quiz tab: create quizzes from a PDF, see generated quizzes, start/retry
/// them, and browse recent attempt history.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key});

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  Future<void> _refresh() async {
    ref.invalidate(quizzesProvider);
    ref.invalidate(quizHistoryProvider);
    ref.invalidate(materialsProvider);
    ref.invalidate(dashboardStatsProvider);
    await ref.read(quizzesProvider.future);
  }

  Future<void> _openUpload() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UploadMaterialScreen()),
    );
    if (!mounted) return;
    ref.invalidate(quizzesProvider);
    ref.invalidate(quizHistoryProvider);
    ref.invalidate(dashboardStatsProvider);
  }

  Future<void> _startQuiz(Quiz quiz) async {
    final quizId = quiz.id;
    if (quizId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizPlayScreen(
          quizId: quizId,
          title: quiz.displayTitle,
          totalSoal: quiz.totalSoal,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(Quiz quiz) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus kuis?'),
        content: Text(
          'Kuis “${quiz.displayTitle}” beserta ${quiz.totalSoal} soal dan '
          'riwayat skornya akan dihapus permanen.',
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
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(quizDaoProvider).deleteQuiz(quiz.id!);
      refreshAfterQuizDeleted(ref, quiz.id!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kuis dihapus')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus kuis: $error')),
      );
    }
  }

  Color _scoreColor(int score) {
    if (score >= 80) return AppColors.green;
    if (score >= 60) return AppColors.orange;
    return AppColors.pink;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = ref.watch(remoteConfigProvider);
    final quizEnabled = config.features.quizFromPdf;
    final showBanner = quizEnabled && config.ui.showBanner;
    final quizzesAsync = ref.watch(quizzesProvider);
    final historyAsync = ref.watch(quizHistoryProvider);
    final quizzes = quizzesAsync.valueOrNull ?? const <Quiz>[];
    final history = (historyAsync.valueOrNull ?? const <QuizResult>[])
        .take(5)
        .toList(growable: false);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
            children: [
              Text('Kuis', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Uji pemahamanmu dengan soal pilihan ganda yang dibuat '
                'langsung dari materi PDF.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              if (showBanner)
                _buildBanner(theme, config.content.bannerText)
              else if (!quizEnabled)
                _buildDisabledNotice(theme),
              if (showBanner || !quizEnabled) const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kuis Kamu',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (quizzesAsync.hasValue)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${quizzes.length} kuis',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (quizzesAsync.isLoading && !quizzesAsync.hasValue)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (quizzesAsync.hasError && !quizzesAsync.hasValue)
                _EmptyCard(
                  icon: Icons.cloud_off_rounded,
                  title: 'Gagal memuat kuis',
                  message: '${quizzesAsync.error}',
                  actionLabel: 'Coba Lagi',
                  onAction: () => ref.invalidate(quizzesProvider),
                )
              else if (quizzes.isEmpty && !quizEnabled)
                const _EmptyCard(
                  icon: Icons.quiz_outlined,
                  title: 'Kuis otomatis sedang nonaktif',
                  message:
                      'Pembuatan kuis dari PDF dinonaktifkan lewat konfigurasi '
                      'server. Kuis yang sudah tersimpan tetap bisa dikerjakan.',
                )
              else if (quizzes.isEmpty)
                _EmptyCard(
                  icon: Icons.quiz_outlined,
                  title: 'Belum ada kuis',
                  message:
                      'Upload PDF materi pertamamu, lalu pilih jumlah 5, 10, '
                      'atau 15 soal. Semua diproses di perangkat tanpa '
                      'internet.',
                  actionLabel: 'Upload Materi PDF',
                  onAction: _openUpload,
                )
              else
                for (var i = 0; i < quizzes.length; i++) ...[
                  _buildQuizCard(theme, quizzes[i]),
                  if (i != quizzes.length - 1) const SizedBox(height: 12),
                ],
              if (history.isNotEmpty) ...[
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Riwayat Terakhir',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '5 terbaru',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final result in history) ...[
                  _HistoryTile(
                    result: result,
                    color: _scoreColor(result.skor),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDisabledNotice(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : AppColors.lavender,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: theme.colorScheme.primary,
              size: 23,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kuis dari PDF sedang nonaktif',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Fitur ini dinonaktifkan lewat konfigurasi server. Kamu '
                  'tetap bisa mengerjakan kuis yang sudah tersimpan.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.42,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner(ThemeData theme, String bannerText) {
    final title = bannerText.trim().isNotEmpty
        ? bannerText.trim()
        : 'Kuis & Flashcard Otomatis dengan AI!';
    const description =
        'Upload materi, biarkan AI NoteKu menyusun soal untukmu.';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.pink],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pilih 5, 10, atau 15 soal pilihan ganda dari teks PDF.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _openUpload,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primaryDark,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Coba Sekarang'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuizCard(ThemeData theme, Quiz quiz) {
    final isDark = theme.brightness == Brightness.dark;
    final best = quiz.bestScore;
    final hasAttempts = quiz.attemptCount > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 12),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.primaryLight],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.quiz_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quiz.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MetaChip(
                          icon: Icons.format_list_numbered_rounded,
                          label: '${quiz.totalSoal} soal',
                          color: theme.colorScheme.primary,
                        ),
                        _MetaChip(
                          icon: best == null
                              ? Icons.hourglass_empty_rounded
                              : Icons.emoji_events_rounded,
                          label: best == null
                              ? 'Belum dikerjakan'
                              : 'Skor terbaik $best',
                          color: best == null
                              ? theme.colorScheme.onSurfaceVariant
                              : AppColors.green,
                        ),
                        if (hasAttempts)
                          _MetaChip(
                            icon: Icons.history_rounded,
                            label: '${quiz.attemptCount}x percobaan',
                            color: AppColors.blue,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Opsi kuis',
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onSelected: (value) {
                  if (value == 'delete') _confirmDelete(quiz);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                          color: AppColors.red,
                        ),
                        SizedBox(width: 10),
                        Text('Hapus Kuis',
                            style: TextStyle(color: AppColors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Dibuat ${DateFormatter.formatShort(quiz.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _startQuiz(quiz),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: Icon(
                    hasAttempts
                        ? Icons.replay_rounded
                        : Icons.play_arrow_rounded,
                    size: 18,
                  ),
                  label: Text(hasAttempts ? 'Ulangi' : 'Mulai'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.11),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.result, required this.color});

  final QuizResult result;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.lavender,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.22 : 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Text(
              '${result.skor}',
              style: theme.textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '${result.benar} benar • ${result.salah} salah • '
                  '${DateFormatter.formatDuration(result.durasiDetik)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            DateFormatter.formatShort(result.selesaiAt),
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.lavender,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
