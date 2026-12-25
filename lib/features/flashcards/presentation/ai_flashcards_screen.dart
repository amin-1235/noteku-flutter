import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/config/server_status.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/server_status_badge.dart';
import '../../../shared/models/course.dart';
import '../../../shared/models/flashcard.dart';
import '../../../shared/models/material.dart';
import '../../../shared/providers/app_providers.dart';
import '../../ai/data/ai_service.dart';
import '../../quiz/domain/quiz_generator.dart';

/// Creates flashcards from a PDF using the server AI endpoint, then saves the
/// approved drafts into the local SQLite database.
class AiFlashcardsScreen extends ConsumerStatefulWidget {
  const AiFlashcardsScreen({super.key, this.initialCourseId});

  /// Preselects the course for the generated cards.
  final int? initialCourseId;

  @override
  ConsumerState<AiFlashcardsScreen> createState() => _AiFlashcardsScreenState();
}

class _AiFlashcardsScreenState extends ConsumerState<AiFlashcardsScreen> {
  bool _extracting = false;
  bool _generating = false;
  bool _saving = false;
  bool _disposed = false;
  String? _error;
  String _extractedText = '';
  String? _sourceName;
  int _count = 5;
  int _courseValue = 0;
  List<AiFlashcardDraft> _generated = const [];
  AiGenerationSource? _source;
  String? _model;
  String? _warning;

  @override
  void initState() {
    super.initState();
    _courseValue = widget.initialCourseId ?? 0;
    final preferred = ref.read(remoteConfigProvider).defaults.aiFlashcardCount;
    if (preferred >= 1 && preferred <= AiService.maxCount) {
      _count = preferred;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _setStateIfMounted(VoidCallback fn) {
    if (!_disposed && mounted) setState(fn);
  }

  bool get _busy => _extracting || _generating || _saving;

  Future<void> _pickPdf() async {
    if (_busy) return;
    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: false,
      );
    } catch (error) {
      _setStateIfMounted(
        () => _error = 'Tidak dapat membuka pemilih berkas: $error',
      );
      return;
    }
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.single;
    final path = picked.path;
    if (path == null) {
      _setStateIfMounted(
        () => _error = 'Berkas tidak dapat diakses di perangkat ini.',
      );
      return;
    }
    if (!picked.name.toLowerCase().endsWith('.pdf')) {
      _setStateIfMounted(
        () => _error = 'Hanya berkas PDF yang didukung untuk flashcard AI.',
      );
      return;
    }
    await _extractFromPath(path, picked.name);
  }

  Future<void> _prepareExisting(StudyMaterial material) async {
    if (_busy) return;
    final courseId = material.courseId;
    if (courseId != null) {
      final courses = ref.read(coursesProvider).valueOrNull ?? const <Course>[];
      if (courses.any((course) => course.id == courseId)) {
        _setStateIfMounted(() => _courseValue = courseId);
      }
    }
    await _extractFromPath(material.path, material.namaFile);
  }

  Future<void> _extractFromPath(String path, String name) async {
    _setStateIfMounted(() {
      _extracting = true;
      _error = null;
      _extractedText = '';
      _sourceName = name;
      _generated = const [];
      _warning = null;
      _source = null;
      _model = null;
    });
    try {
      final text = await QuizGenerator.extractTextFromPdf(path);
      if (!mounted) return;
      if (text.length < AiService.minCharacters) {
        _setStateIfMounted(() {
          _extracting = false;
          _sourceName = null;
          _error = 'Materi terlalu pendek. Gunakan PDF berisi teks minimal '
              '${AiService.minCharacters} karakter untuk membuat flashcard.';
        });
        return;
      }
      _setStateIfMounted(() {
        _extracting = false;
        _extractedText = text;
      });
    } catch (error) {
      _setStateIfMounted(() {
        _extracting = false;
        _sourceName = null;
        _error = error is QuizGenerationException
            ? error.message
            : 'Gagal membaca teks PDF: $error';
      });
    }
  }

  void _resetSource() {
    if (_busy) return;
    setState(() {
      _extractedText = '';
      _sourceName = null;
      _error = null;
      _generated = const [];
      _warning = null;
      _source = null;
      _model = null;
    });
  }

  Future<void> _generate() async {
    if (_busy || _extractedText.isEmpty) return;
    setState(() {
      _generating = true;
      _error = null;
      _generated = const [];
      _warning = null;
      _source = null;
      _model = null;
    });
    final serverStatus = ref.read(serverStatusProvider.notifier);
    try {
      final result = await ref.read(aiServiceProvider).generateFlashcards(
            text: _extractedText,
            count: _count,
            title: _sourceName,
            course: _selectedCourseName(),
          );
      serverStatus.markConnected();
      _setStateIfMounted(() {
        _generating = false;
        _generated = result.items;
        _source = result.source;
        _model = result.model;
        _warning = result.warning;
      });
    } on AiGenerationException catch (error) {
      if (error.isOffline) serverStatus.markOffline();
      _setStateIfMounted(() {
        _generating = false;
        _error = error.isOffline
            ? '${error.message}\nKamu tetap bisa membuat flashcard manual '
                'tanpa internet.'
            : error.message;
      });
    } catch (error) {
      _setStateIfMounted(() {
        _generating = false;
        _error = 'Gagal membuat flashcard dengan AI: $error';
      });
    }
  }

  String? _selectedCourseName() {
    final courses = ref.read(coursesProvider).valueOrNull ?? const <Course>[];
    for (final course in courses) {
      if (course.id == _courseValue) return course.nama;
    }
    return null;
  }

  Future<void> _saveAll() async {
    if (_busy || _generated.isEmpty) return;
    setState(() => _saving = true);
    final dao = ref.read(flashcardDaoProvider);
    final courseId = _courseValue == 0 ? null : _courseValue;
    try {
      for (final draft in _generated) {
        await dao.insert(
          Flashcard(
            courseId: courseId,
            question: draft.question,
            answer: draft.answer,
          ),
        );
      }
      refreshAfterFlashcardChange(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      _setStateIfMounted(() {
        _saving = false;
        _error = 'Gagal menyimpan flashcard: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = ref.watch(coursesProvider).valueOrNull ?? const <Course>[];
    final materialsAsync = ref.watch(materialsProvider);
    final effectiveCourse =
        courses.any((course) => course.id == _courseValue) ? _courseValue : 0;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Flashcard dengan AI'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            _buildHero(theme),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: ServerStatusBadge(),
            ),
            const SizedBox(height: 20),
            _sectionTitle(theme, '1. Pilih Materi PDF'),
            const SizedBox(height: 10),
            if (_extractedText.isEmpty)
              _buildSourcePicker(theme, materialsAsync)
            else
              _buildPreparedPanel(theme),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _buildErrorCard(theme, _error!),
            ],
            if (_extractedText.isNotEmpty) ...[
              const SizedBox(height: 22),
              _sectionTitle(theme, '2. Atur Pembuatan AI'),
              const SizedBox(height: 10),
              _buildGeneratorCard(theme, courses, effectiveCourse),
            ],
            if (_generated.isNotEmpty) ...[
              const SizedBox(height: 24),
              _buildResultHeader(theme),
              if (_warning != null) ...[
                const SizedBox(height: 10),
                _buildWarningCard(theme, _warning!),
              ],
              const SizedBox(height: 12),
              for (var i = 0; i < _generated.length; i++) ...[
                _buildDraftCard(theme, i + 1, _generated[i]),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _saveAll,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : const Icon(Icons.save_alt_rounded),
                  label: Text(
                    _saving
                        ? 'Menyimpan...'
                        : 'Simpan Semua Flashcard (${_generated.length})',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w800, fontSize: 16),
    );
  }

  Widget _buildHero(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF2D2249), Color(0xFF1F1835)]
              : const [AppColors.lavender, AppColors.pastel],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : const Color(0xFFE2D9F8),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, Color(0xFF9B7CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 25,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buat Flashcard dengan AI',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pilih PDF materi, lalu AI menyusun pertanyaan dan jawaban '
                  'yang siap kamu ulang. Hasilnya bisa diperiksa dulu sebelum '
                  'disimpan ke perangkat.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSourcePicker(
    ThemeData theme,
    AsyncValue<List<StudyMaterial>> materialsAsync,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: _busy ? null : _pickPdf,
            icon: _extracting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.picture_as_pdf_rounded, size: 19),
            label: Text(_extracting ? 'Membaca PDF...' : 'Pilih File PDF'),
          ),
          if (_extracting) ...[
            const SizedBox(height: 12),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(minHeight: 6),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            'Atau gunakan materi tersimpan:',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          materialsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
            ),
            error: (error, _) => Text(
              'Gagal memuat materi tersimpan: $error',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.red),
            ),
            data: (materials) {
              if (materials.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkInput : AppColors.pastel,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Belum ada materi tersimpan. Pilih file PDF di atas atau '
                    'unggah lewat menu Upload Materi.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final material in materials) ...[
                    Material(
                      color: isDark ? AppColors.darkInput : AppColors.pastel,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _busy ? null : () => _prepareExisting(material),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.picture_as_pdf_outlined,
                                color: AppColors.red,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      material.namaFile,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.w700),
                                    ),
                                    if (material.courseName != null)
                                      Text(
                                        material.courseName!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPreparedPanel(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final preview = _extractedText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final snippet =
        preview.length <= 170 ? preview : '${preview.substring(0, 170)}…';
    return Container(
      padding: const EdgeInsets.all(14),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color:
                      AppColors.green.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.green,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _sourceName ?? 'Materi siap',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_extractedText.length} karakter • '
                      '${QuizGenerator.countWords(_extractedText)} kata',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _resetSource,
                child: const Text('Ganti'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkInput : AppColors.pastel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              snippet,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeneratorCard(
    ThemeData theme,
    List<Course> courses,
    int effectiveCourse,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    final counts = <int>{5, 10, 15, _count}.toList()..sort();
    return Container(
      padding: const EdgeInsets.all(16),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Jumlah Flashcard',
            style: theme.textTheme.labelLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (final count in counts)
                ButtonSegment(value: count, label: Text('$count Kartu')),
            ],
            selected: {_count},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: _busy
                ? null
                : (selection) => setState(() => _count = selection.first),
          ),
          const SizedBox(height: 14),
          InputDecorator(
            decoration: InputDecoration(
              labelText: 'Mata kuliah untuk flashcard (opsional)',
              prefixIcon: const Icon(Icons.menu_book_rounded),
              contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              enabled: !_busy,
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: effectiveCourse,
                isExpanded: true,
                menuMaxHeight: 340,
                borderRadius: BorderRadius.circular(16),
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _courseValue = value ?? 0),
                items: [
                  const DropdownMenuItem<int>(
                    value: 0,
                    child: Text('Umum (tanpa mata kuliah)'),
                  ),
                  for (final course in courses)
                    DropdownMenuItem<int>(
                      value: course.id,
                      child: Text(
                        course.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _generate,
            icon: _generating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.auto_awesome_rounded, size: 19),
            label: Text(
              _generating
                  ? 'AI sedang menyusun flashcard...'
                  : _generated.isEmpty
                      ? 'Buat Flashcard dengan AI'
                      : 'Buat Ulang dengan AI',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultHeader(ThemeData theme) {
    final usedAi = _source == AiGenerationSource.ai;
    final color = usedAi ? AppColors.green : AppColors.orange;
    return Row(
      children: [
        Expanded(child: _sectionTitle(theme, '3. Pratinjau Hasil')),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                usedAi ? Icons.auto_awesome_rounded : Icons.settings_rounded,
                size: 12,
                color: color,
              ),
              const SizedBox(width: 4),
              Text(
                usedAi
                    ? (_model == null ? 'Dibuat AI' : 'AI • $_model')
                    : 'Generator lokal',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDraftCard(ThemeData theme, int number, AiFlashcardDraft draft) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.12),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft.question,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontSize: 14, height: 1.35),
                ),
                const SizedBox(height: 5),
                Text(
                  'Jawaban: ${draft.answer}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWarningCard(ThemeData theme, String message) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.orange.withValues(alpha: isDark ? 0.36 : 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.orange,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(ThemeData theme, String message) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: isDark ? 0.18 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.red.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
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
              style: theme.textTheme.bodySmall?.copyWith(
                color:
                    isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
