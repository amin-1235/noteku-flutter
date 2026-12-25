import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../shared/models/quiz.dart';
import '../../../shared/providers/app_providers.dart';
import 'quiz_play_screen.dart';

/// Score summary + full answer review for a finished quiz attempt.
class QuizResultScreen extends ConsumerWidget {
  const QuizResultScreen({super.key, required this.quizId, this.result});

  final int quizId;
  final QuizResult? result;

  Color _scoreColor(int score) {
    if (score >= 80) return AppColors.green;
    if (score >= 60) return AppColors.orange;
    return AppColors.pink;
  }

  String _scoreMessage(int score) {
    if (score >= 80) return 'Luar biasa! Pemahamanmu sangat baik.';
    if (score >= 60) return 'Bagus! Tingkatkan lagi sedikit lagi.';
    return 'Jangan menyerah, pelajari kembali materinya lalu coba lagi.';
  }

  void _retry(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => QuizPlayScreen(quizId: quizId)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final AsyncValue<QuizResult?> resultAsync = result != null
        ? AsyncData<QuizResult?>(result)
        : ref.watch(quizLatestResultProvider(quizId));
    final questionsAsync = ref.watch(quizQuestionsProvider(quizId));

    final loadingResult = resultAsync.isLoading && !resultAsync.hasValue;
    final loadingQuestions =
        questionsAsync.isLoading && !questionsAsync.hasValue;

    final appBar = AppBar(
      automaticallyImplyLeading: false,
      leading: IconButton(
        tooltip: 'Tutup',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: const Text('Hasil Kuis'),
    );

    if (loadingResult || loadingQuestions) {
      return Scaffold(
        appBar: appBar,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final error = resultAsync.error ?? questionsAsync.error;
    if (error != null) {
      return Scaffold(
        appBar: appBar,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 54,
                  color: AppColors.primaryLight,
                ),
                const SizedBox(height: 14),
                Text(
                  'Gagal memuat hasil kuis',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () {
                    ref.invalidate(quizLatestResultProvider(quizId));
                    ref.invalidate(quizQuestionsProvider(quizId));
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final latest = resultAsync.valueOrNull;
    final questions = questionsAsync.valueOrNull ?? const <QuizQuestion>[];
    if (latest == null) {
      return Scaffold(
        appBar: appBar,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.assignment_outlined,
                  size: 54,
                  color: AppColors.primaryLight,
                ),
                const SizedBox(height: 14),
                Text(
                  'Hasil kuis belum tersedia',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Selesaikan kuis terlebih dahulu untuk melihat skor dan '
                  'pembahasannya.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () => _retry(context),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Mulai Kuis'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // `result` below only depends on the non-null local value.
    final quizResult = latest;
    final scoreColor = _scoreColor(quizResult.skor);
    final isDark = theme.brightness == Brightness.dark;
    final correctCount = quizResult.benar;
    final totalSoal = quizResult.totalSoal ?? questions.length;

    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: scoreColor.withValues(alpha: 0.28)),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scoreColor.withValues(alpha: isDark ? 0.22 : 0.12),
                    theme.colorScheme.surface,
                  ],
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 118,
                    height: 118,
                    child: Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: (quizResult.skor / 100).clamp(0.0, 1.0),
                          strokeWidth: 10,
                          strokeCap: StrokeCap.round,
                          backgroundColor: scoreColor.withValues(alpha: 0.16),
                          color: scoreColor,
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${quizResult.skor}',
                              style: theme.textTheme.headlineLarge?.copyWith(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: scoreColor,
                                height: 1.05,
                              ),
                            ),
                            Text(
                              'dari 100',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scoreColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            'HASIL KUIS',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scoreColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 10.5,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          quizResult.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _scoreMessage(quizResult.skor),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.event_available_rounded,
                              size: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                DateFormatter.formatDateTime(
                                  quizResult.selesaiAt,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _StatBox(
                    icon: Icons.check_circle_rounded,
                    color: AppColors.green,
                    value: '$correctCount',
                    label: 'Benar',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatBox(
                    icon: Icons.cancel_rounded,
                    color: AppColors.red,
                    value: '${quizResult.salah}',
                    label: 'Salah',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatBox(
                    icon: Icons.timer_rounded,
                    color: AppColors.blue,
                    value: DateFormatter.formatDuration(quizResult.durasiDetik),
                    label: 'Durasi',
                    compactValue: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pembahasan Jawaban',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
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
                    '$correctCount / $totalSoal benar',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                _LegendDot(color: AppColors.green, label: 'Jawaban benar'),
                _LegendDot(color: AppColors.red, label: 'Pilihanmu salah'),
              ],
            ),
            const SizedBox(height: 12),
            if (questions.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Text(
                  'Detail soal tidak tersedia, tetapi skormu sudah tersimpan.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var i = 0; i < questions.length; i++) ...[
                _ReviewCard(index: i, question: questions[i]),
                if (i != questions.length - 1) const SizedBox(height: 12),
              ],
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(20, 10, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _retry(context),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Ulangi Kuis'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Selesai'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.compactValue = false,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final bool compactValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : AppColors.lavender,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          SizedBox(
            height: 26,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: compactValue ? 14 : 19,
                  color: color,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.index, required this.question});

  final int index;
  final QuizQuestion question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final correct = question.isCorrect;
    final statusColor = correct ? AppColors.green : AppColors.red;
    final answered = question.userAnswer != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${index + 1}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  question.question,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                correct
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                color: statusColor,
                size: 22,
              ),
            ],
          ),
          if (!answered) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 40),
              child: Text(
                'Tidak dijawab',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.red,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          for (var i = 0; i < QuizQuestion.letters.length; i++) ...[
            _ReviewOption(
              letter: QuizQuestion.letters[i],
              text: question.options[i],
              isCorrect: QuizQuestion.letters[i] == question.correctAnswer,
              isUserAnswer: QuizQuestion.letters[i] == question.userAnswer,
            ),
            if (i != QuizQuestion.letters.length - 1) const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _ReviewOption extends StatelessWidget {
  const _ReviewOption({
    required this.letter,
    required this.text,
    required this.isCorrect,
    required this.isUserAnswer,
  });

  final String letter;
  final String text;
  final bool isCorrect;
  final bool isUserAnswer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wrongChoice = isUserAnswer && !isCorrect;

    final Color? background = isCorrect
        ? AppColors.green.withValues(alpha: 0.11)
        : wrongChoice
            ? AppColors.red.withValues(alpha: 0.09)
            : null;
    final Color foreground = isCorrect
        ? AppColors.green
        : wrongChoice
            ? AppColors.red
            : theme.colorScheme.onSurfaceVariant;

    final IconData icon = isCorrect
        ? Icons.check_circle_rounded
        : wrongChoice
            ? Icons.cancel_rounded
            : Icons.radio_button_unchecked_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: foreground),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$letter. ',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: isCorrect || wrongChoice
                          ? foreground
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  TextSpan(
                    text: text,
                    style: TextStyle(
                      fontWeight:
                          isCorrect || wrongChoice ? FontWeight.w700 : FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          if (wrongChoice) ...[
            const SizedBox(width: 8),
            Container(
              margin: const EdgeInsets.only(top: 1),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                'Pilihanmu',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.red,
                  fontWeight: FontWeight.w800,
                  fontSize: 9.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
