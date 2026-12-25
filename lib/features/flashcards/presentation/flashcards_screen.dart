import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../shared/models/course.dart';
import '../../../shared/models/flashcard.dart';
import '../../../shared/providers/app_providers.dart';
import 'ai_flashcards_screen.dart';

/// Flashcard library: browse, create/edit/delete cards, and start a review
/// session where cards are flipped to reveal the answer.
class FlashcardsScreen extends ConsumerStatefulWidget {
  const FlashcardsScreen({
    super.key,
    this.startWithForm = false,
    this.initialCourseId,
    this.initialCourseName,
  });

  /// When true, opens the "new flashcard" sheet right after the first frame.
  final bool startWithForm;

  /// Preselects a course filter (and default course for new cards).
  final int? initialCourseId;

  /// Optional course title shown when opened from a course detail page.
  final String? initialCourseName;

  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  int? _selectedCourseId;

  @override
  void initState() {
    super.initState();
    _selectedCourseId = widget.initialCourseId;
    if (widget.startWithForm) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openForm();
      });
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(flashcardsProvider);
    ref.invalidate(coursesProvider);
    await ref.read(flashcardsProvider.future);
  }

  Future<void> _openForm({Flashcard? flashcard}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FlashcardFormSheet(
        flashcard: flashcard,
        initialCourseId: _selectedCourseId,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            flashcard == null
                ? 'Flashcard baru berhasil dibuat'
                : 'Flashcard berhasil diperbarui',
          ),
        ),
      );
    }
  }

  Future<void> _openAiGenerator() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AiFlashcardsScreen(initialCourseId: _selectedCourseId),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Flashcard AI berhasil dibuat')),
      );
    }
  }

  Future<void> _confirmDelete(Flashcard flashcard) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus flashcard?'),
        content: Text(
          'Flashcard “${flashcard.question}” akan dihapus permanen.',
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
      await ref.read(flashcardDaoProvider).delete(flashcard.id!);
      refreshAfterFlashcardChange(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Flashcard dihapus')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus flashcard: $error')),
      );
    }
  }

  void _startReview(List<Flashcard> cards) {
    if (cards.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlashcardReviewScreen(flashcards: cards),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardsAsync = ref.watch(flashcardsProvider);
    final courses = ref.watch(coursesProvider).valueOrNull ?? const <Course>[];
    final allCards = cardsAsync.valueOrNull ?? const <Flashcard>[];
    final aiEnabled = ref.watch(remoteConfigProvider).features.aiGeneration;

    final activeCourseId = courses.any((c) => c.id == _selectedCourseId)
        ? _selectedCourseId
        : null;
    final cards = activeCourseId == null
        ? allCards
        : allCards.where((c) => c.courseId == activeCourseId).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Flashcard Baru'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: theme.colorScheme.surface,
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.initialCourseName ?? 'Flashcard',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 24,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          cardsAsync.hasValue
                              ? '${allCards.length} kartu siap diulang kapan saja'
                              : 'Hafalkan konsep penting dengan kartu tanya-jawab',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: cards.isEmpty ? null : () => _startReview(cards),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.style_rounded, size: 18),
                    label: const Text('Review'),
                  ),
                ],
              ),
            ),
            if (aiEnabled) ...[
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _AiFlashcardBanner(onTap: _openAiGenerator),
              ),
            ],
            const SizedBox(height: 14),
            if (courses.isNotEmpty)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    _CourseFilterPill(
                      label: 'Semua',
                      selected: activeCourseId == null,
                      onTap: () => setState(() => _selectedCourseId = null),
                    ),
                    for (final course in courses) ...[
                      const SizedBox(width: 8),
                      _CourseFilterPill(
                        label: course.nama,
                        color: AppColors.fromHex(course.warna),
                        selected: activeCourseId == course.id,
                        onTap: () =>
                            setState(() => _selectedCourseId = course.id),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: cardsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
                  children: [
                    _FlashcardMessage(
                      icon: Icons.cloud_off_rounded,
                      title: 'Gagal memuat flashcard',
                      message: '$error',
                      actionLabel: 'Coba Lagi',
                      onAction: () => ref.invalidate(flashcardsProvider),
                    ),
                  ],
                ),
                data: (_) {
                  if (cards.isEmpty) {
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
                        children: [
                          _FlashcardMessage(
                            icon: Icons.style_rounded,
                            title: activeCourseId == null
                                ? 'Belum ada flashcard'
                                : 'Belum ada flashcard di mata kuliah ini',
                            message:
                                'Buat kartu manual untuk istilah, rumus, atau '
                                'konsep yang sulit diingat, atau pilih PDF lewat '
                                'tombol “Buat Flashcard dengan AI” di atas. '
                                'Ketuk kartu saat review untuk melihat jawabannya.',
                            actionLabel: activeCourseId == null
                                ? 'Buat Flashcard Pertama'
                                : 'Buat Flashcard',
                            onAction: () => _openForm(),
                          ),
                        ],
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                      itemCount: cards.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final card = cards[index];
                        final accent = card.courseColor != null
                            ? AppColors.fromHex(card.courseColor!)
                            : AppColors.primary;
                        return Container(
                          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : AppColors.lavender,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: accent.withValues(
                                    alpha: isDark ? 0.22 : 0.13,
                                  ),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(
                                  Icons.help_outline_rounded,
                                  color: accent,
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      card.question,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        fontSize: 14.5,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Jawaban: ${card.answer}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(
                                          alpha: isDark ? 0.22 : 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        card.courseName ?? 'Umum',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: accent,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Opsi flashcard',
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  Icons.more_horiz_rounded,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                onSelected: (value) {
                                  if (value == 'edit') {
                                    _openForm(flashcard: card);
                                  }
                                  if (value == 'delete') {
                                    _confirmDelete(card);
                                  }
                                },
                                itemBuilder: (context) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Row(
                                      children: [
                                        Icon(Icons.edit_outlined, size: 19),
                                        SizedBox(width: 10),
                                        Text('Ubah'),
                                      ],
                                    ),
                                  ),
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
                                        Text(
                                          'Hapus',
                                          style: TextStyle(
                                            color: AppColors.red,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiFlashcardBanner extends StatelessWidget {
  const _AiFlashcardBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.accent.withValues(alpha: isDark ? 0.32 : 0.5),
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.accent.withValues(alpha: isDark ? 0.2 : 0.28),
                AppColors.pink.withValues(alpha: isDark ? 0.16 : 0.1),
              ],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.accent, AppColors.pink],
                  ),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Buat Flashcard dengan AI',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pilih PDF materi, AI menyusun kartu tanya-jawab',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.arrow_forward_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseFilterPill extends StatelessWidget {
  const _CourseFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = AppColors.primary,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: selected ? color : theme.colorScheme.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? color
              : isDark
                  ? Colors.white.withValues(alpha: 0.09)
                  : AppColors.lavender,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color:
                  selected ? Colors.white : theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _FlashcardMessage extends StatelessWidget {
  const _FlashcardMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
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
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 18),
          FilledButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _FlashcardFormSheet extends ConsumerStatefulWidget {
  const _FlashcardFormSheet({this.flashcard, this.initialCourseId});

  final Flashcard? flashcard;
  final int? initialCourseId;

  @override
  ConsumerState<_FlashcardFormSheet> createState() =>
      _FlashcardFormSheetState();
}

class _FlashcardFormSheetState extends ConsumerState<_FlashcardFormSheet> {
  late final TextEditingController _questionController;
  late final TextEditingController _answerController;
  late int _courseValue;
  String? _questionError;
  String? _answerError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _questionController = TextEditingController(
      text: widget.flashcard?.question ?? '',
    );
    _answerController = TextEditingController(
      text: widget.flashcard?.answer ?? '',
    );
    _courseValue = widget.flashcard?.courseId ?? widget.initialCourseId ?? 0;
  }

  @override
  void dispose() {
    _questionController.dispose();
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final question = _questionController.text.trim();
    final answer = _answerController.text.trim();

    setState(() {
      _questionError = question.isEmpty ? 'Pertanyaan wajib diisi' : null;
      _answerError = answer.isEmpty ? 'Jawaban wajib diisi' : null;
    });
    if (question.isEmpty || answer.isEmpty) return;

    setState(() => _saving = true);
    final dao = ref.read(flashcardDaoProvider);
    final courseId = _courseValue == 0 ? null : _courseValue;
    final existing = widget.flashcard;

    try {
      if (existing == null) {
        await dao.insert(
          Flashcard(
            courseId: courseId,
            question: question,
            answer: answer,
          ),
        );
      } else {
        await dao.update(
          existing.copyWith(
            courseId: courseId,
            question: question,
            answer: answer,
          ),
        );
      }
      refreshAfterFlashcardChange(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan flashcard: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final contentBottom =
        (bottomInset > safeBottom ? bottomInset : safeBottom) + 20;
    final courses = ref.watch(coursesProvider).valueOrNull ?? const <Course>[];

    // Keep the dropdown value valid if its course was deleted meanwhile.
    final validValue =
        courses.any((c) => c.id == _courseValue) ? _courseValue : 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, contentBottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.flashcard == null ? 'Flashcard Baru' : 'Ubah Flashcard',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Tulis satu pertanyaan singkat dan jawaban yang jelas.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _questionController,
              autofocus: widget.flashcard == null,
              minLines: 2,
              maxLines: 5,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Pertanyaan',
                hintText: 'Contoh: Apa fungsi primary key?',
                alignLabelWithHint: true,
                errorText: _questionError,
                counterText: '',
              ),
              onChanged: (_) {
                if (_questionError != null) {
                  setState(() => _questionError = null);
                }
              },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _answerController,
              minLines: 3,
              maxLines: 7,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Jawaban',
                hintText:
                    'Contoh: Kolom yang nilainya unik untuk setiap baris tabel.',
                alignLabelWithHint: true,
                errorText: _answerError,
                counterText: '',
              ),
              onChanged: (_) {
                if (_answerError != null) {
                  setState(() => _answerError = null);
                }
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: validValue,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Mata Kuliah (opsional)',
                prefixIcon: Icon(Icons.menu_book_rounded),
              ),
              items: [
                const DropdownMenuItem<int>(
                  value: 0,
                  child: Text('Umum (tanpa mata kuliah)'),
                ),
                ...courses.map(
                  (course) => DropdownMenuItem<int>(
                    value: course.id!,
                    child: Text(course.nama, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _courseValue = value ?? 0),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_saving ? 'Menyimpan...' : 'Simpan Flashcard'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Flip-card review mode. Tap a card (or the "Lihat Jawaban" button) to reveal
/// the answer, then mark whether the card was understood.
class FlashcardReviewScreen extends StatefulWidget {
  const FlashcardReviewScreen({super.key, required this.flashcards});

  final List<Flashcard> flashcards;

  @override
  State<FlashcardReviewScreen> createState() => _FlashcardReviewScreenState();
}

class _FlashcardReviewScreenState extends State<FlashcardReviewScreen> {
  int _index = 0;
  bool _showAnswer = false;
  bool _finished = false;
  int _understood = 0;

  void _answer(bool understood) {
    if (understood) _understood++;
    if (_index >= widget.flashcards.length - 1) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _showAnswer = false;
    });
  }

  void _restart() {
    setState(() {
      _index = 0;
      _showAnswer = false;
      _finished = false;
      _understood = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final total = widget.flashcards.length;
    final current = widget.flashcards[_index];
    final accent = current.courseColor != null
        ? AppColors.fromHex(current.courseColor!)
        : AppColors.primary;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Mode Review'),
      ),
      body: SafeArea(
        child: _finished
            ? _buildSummary(theme, total)
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: (_index + 1) / total,
                              minHeight: 8,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${_index + 1} / $total',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _showAnswer = !_showAnswer),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: ScaleTransition(
                                scale: Tween<double>(
                                  begin: 0.97,
                                  end: 1,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: Container(
                            key: ValueKey(
                              '${current.id}-$_index-$_showAnswer',
                            ),
                            width: double.infinity,
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: (_showAnswer ? AppColors.green : accent)
                                    .withValues(alpha: 0.35),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  (_showAnswer ? AppColors.green : accent)
                                      .withValues(
                                    alpha: isDark ? 0.2 : 0.1,
                                  ),
                                  theme.colorScheme.surface,
                                ],
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        (_showAnswer ? AppColors.green : accent)
                                            .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    _showAnswer ? 'JAWABAN' : 'PERTANYAAN',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: _showAnswer
                                          ? AppColors.green
                                          : accent,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                                if (current.courseName != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    current.courseName!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 20),
                                Text(
                                  _showAnswer
                                      ? current.answer
                                      : current.question,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontSize: _showAnswer ? 18 : 21,
                                    height: 1.45,
                                    fontWeight: _showAnswer
                                        ? FontWeight.w600
                                        : FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.touch_app_rounded,
                                      size: 15,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        _showAnswer
                                            ? 'Ketuk kartu untuk kembali ke pertanyaan'
                                            : 'Ketuk kartu untuk melihat jawaban',
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _showAnswer = !_showAnswer),
                      icon: Icon(
                        _showAnswer
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _showAnswer ? 'Sembunyikan Jawaban' : 'Lihat Jawaban',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _answer(false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.orange,
                              side: BorderSide(
                                color: AppColors.orange.withValues(alpha: 0.4),
                              ),
                            ),
                            icon: const Icon(
                              Icons.refresh_rounded,
                              size: 18,
                            ),
                            label: const Text('Belum Paham'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => _answer(true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.green,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 18,
                            ),
                            label: const Text('Paham'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSummary(ThemeData theme, int total) {
    final isDark = theme.brightness == Brightness.dark;
    final percent = total == 0 ? 0.0 : _understood / total;
    final message = percent >= 0.8
        ? 'Luar biasa! Konsepmu sudah kuat. 💪'
        : percent >= 0.5
            ? 'Bagus! Ulangi kartu yang belum paham agar makin mantap.'
            : 'Tidak masalah, ulangi lagi sampai semua kartu terasa mudah.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 34,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : AppColors.lavender,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(
                          alpha: isDark ? 0.22 : 0.12,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.emoji_events_rounded,
                        color: AppColors.green,
                        size: 42,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Review Selesai!',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Kamu memahami $_understood dari $total kartu.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: percent,
                        minHeight: 10,
                        color: AppColors.green,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(percent * 100).round()}% dipahami',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.green,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _restart,
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Ulangi'),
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
        ],
      ),
    );
  }
}
