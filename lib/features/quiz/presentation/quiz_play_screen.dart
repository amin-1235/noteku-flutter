import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../shared/models/quiz.dart';
import '../../../shared/providers/app_providers.dart';
import 'quiz_result_screen.dart';

/// Plays one quiz: one question at a time, elapsed timer, then saves the
/// `user_answer`s and a `QuizResult` (skor, benar, salah, durasi_detik).
class QuizPlayScreen extends ConsumerStatefulWidget {
  const QuizPlayScreen({
    super.key,
    required this.quizId,
    this.title,
    this.totalSoal,
  });

  final int quizId;
  final String? title;
  final int? totalSoal;

  @override
  ConsumerState<QuizPlayScreen> createState() => _QuizPlayScreenState();
}

class _QuizPlayScreenState extends ConsumerState<QuizPlayScreen> {
  Quiz? _quiz;
  List<QuizQuestion>? _questions;
  bool _loading = true;
  String? _error;
  final Map<int, String> _answers = {};
  int _index = 0;
  Timer? _ticker;
  final Stopwatch _stopwatch = Stopwatch();
  Duration _elapsed = Duration.zero;
  bool _submitting = false;
  bool _leaving = false;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    _startTicker();
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _stopwatch.stop();
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _stopwatch.start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed = _stopwatch.elapsed);
    });
  }

  Future<void> _load() async {
    try {
      final dao = ref.read(quizDaoProvider);
      final quiz = await dao.getQuiz(widget.quizId);
      final questions = await dao.getQuestions(widget.quizId);
      if (!mounted) return;
      if (questions.isEmpty) {
        _ticker?.cancel();
        _stopwatch.stop();
        setState(() {
          _loading = false;
          _error = 'Kuis ini tidak memiliki soal.';
        });
        return;
      }
      setState(() {
        _quiz = quiz;
        _questions = questions;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      _ticker?.cancel();
      _stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal memuat kuis: $error';
      });
    }
  }

  Future<bool> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari kuis?'),
        content: const Text('Jawaban dan waktu pengerjaanmu tidak akan disimpan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Lanjut Mengerjakan'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    return leave == true;
  }

  Future<void> _handleExit() async {
    if (_submitting || _exiting || _leaving) return;
    _exiting = true;
    try {
      final leave = await _confirmExit();
      if (!leave || !mounted) return;
      _ticker?.cancel();
      _stopwatch.stop();
      setState(() => _leaving = true);
      Navigator.of(context).pop();
    } finally {
      _exiting = false;
    }
  }

  void _goPrevious() {
    if (_submitting || _index <= 0) return;
    setState(() => _index--);
  }

  void _nextOrFinish() {
    final questions = _questions;
    if (_submitting || questions == null) return;
    if (_index < questions.length - 1) {
      setState(() => _index++);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    if (_submitting) return;
    final questions = _questions;
    if (questions == null || questions.isEmpty) return;
    final unanswered = questions.where((q) => !_answers.containsKey(q.id)).length;
    if (unanswered > 0) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Selesaikan kuis?'),
          content: Text(
            'Masih ada $unanswered soal yang belum dijawab. Soal kosong dihitung salah.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Kembali'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Selesaikan'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    final elapsedAtFinish = _stopwatch.elapsed;
    setState(() {
      _submitting = true;
      _elapsed = elapsedAtFinish;
    });
    _ticker?.cancel();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dao = ref.read(quizDaoProvider);
      var benar = 0;
      for (final question in questions) {
        final answer = _answers[question.id];
        if (answer != null && answer.toUpperCase() == question.correctAnswer.toUpperCase()) {
          benar++;
        }
        await dao.updateUserAnswer(question.id!, answer);
      }
      final salah = questions.length - benar;
      final skor = (benar * 100 / questions.length).round();
      final durasi = elapsedAtFinish.inSeconds;
      await dao.saveResult(
        quizId: widget.quizId,
        skor: skor,
        benar: benar,
        salah: salah,
        durasiDetik: durasi,
      );
      final result = await dao.getLatestResult(widget.quizId);
      if (!mounted) return;
      invalidateAllData(ref);
      _leaving = true;
      navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => QuizResultScreen(quizId: widget.quizId, result: result),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _startTicker();
      messenger.showSnackBar(
        SnackBar(content: Text('Gagal menyimpan hasil kuis: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final questions = _questions;
    final quiz = _quiz;
    final title = widget.title ?? quiz?.displayTitle ?? 'Kuis';
    final current = (questions != null && _index < questions.length) ? questions[_index] : null;
    final total = questions?.length ?? widget.totalSoal ?? 0;

    return PopScope(
      canPop: _leaving,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleExit();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Kembali',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _submitting ? null : _handleExit,
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              if (questions != null)
                Text(
                  'Soal ${_index + 1} dari ${questions.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
          actions: [
            if (questions != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 15,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          DateFormatter.formatClock(_elapsed.inSeconds),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: _buildBody(theme, current, questions, total),
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    QuizQuestion? current,
    List<QuizQuestion>? questions,
    int total,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || questions == null || questions.isEmpty || current == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.red.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.error_outline_rounded, size: 34, color: AppColors.red),
              ),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Kuis tidak dapat dimuat.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kembali'),
              ),
            ],
          ),
        ),
      );
    }

    final isLast = _index >= questions.length - 1;
    final selected = _answers[current.id];
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      'Soal ${_index + 1}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Terjawab ${_answers.length}/$total',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (_index + 1) / questions.length,
                    minHeight: 8,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: theme.brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.06)
                          : AppColors.lavender,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'PILIHAN GANDA',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        current.question,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < 4; i++) ...[
                  _OptionTile(
                    letter: QuizQuestion.letters[i],
                    text: current.options[i],
                    selected: selected == QuizQuestion.letters[i],
                    onTap: _submitting || current.id == null
                        ? null
                        : () => setState(() => _answers[current.id!] = QuizQuestion.letters[i]),
                  ),
                  const SizedBox(height: 10),
                ],
                Center(
                  child: Text(
                    'Pilih satu jawaban yang paling tepat.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
            ),
            child: Row(
              children: [
                if (_index > 0) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _submitting ? null : _goPrevious,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Sebelumnya'),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _submitting ? null : _nextOrFinish,
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : Icon(
                            isLast ? Icons.check_circle_rounded : Icons.arrow_forward_rounded,
                            size: 19,
                          ),
                    label: Text(
                      isLast ? (_submitting ? 'Menghitung...' : 'Selesaikan') : 'Berikutnya',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.letter,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final String text;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(16);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: isDark ? 0.22 : 0.08)
          : theme.colorScheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : (isDark ? Colors.white.withValues(alpha: 0.08) : AppColors.lavender),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? theme.colorScheme.primary
                      : (isDark ? const Color(0xFF2A2340) : AppColors.pastel),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  letter,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: selected ? Colors.white : theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 14,
                    height: 1.35,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
