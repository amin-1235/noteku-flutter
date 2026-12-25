import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/config/server_status.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../shared/models/course.dart';
import '../../../shared/models/material.dart';
import '../../../shared/models/quiz.dart';
import '../../../shared/providers/app_providers.dart';
import '../../ai/data/ai_service.dart';
import '../domain/quiz_generator.dart';
import 'quiz_play_screen.dart';

/// Tab "Kuis" (also pushed from materials): pick a PDF, extract text on-device,
/// choose 5/10/15 questions and start the quiz. Lists saved quizzes too.
class QuizSetupScreen extends ConsumerStatefulWidget {
  const QuizSetupScreen({super.key, this.initialMaterialId});

  final int? initialMaterialId;

  @override
  ConsumerState<QuizSetupScreen> createState() => _QuizSetupScreenState();
}

class _QuizSetupScreenState extends ConsumerState<QuizSetupScreen> {
  bool _extracting = false;
  bool _generating = false;
  bool _initialHandled = false;
  bool _disposed = false;
  String? _error;
  String _extractedText = '';
  String? _sourceName;
  int? _preparedMaterialId;
  int _questionCount = 5;
  int _newPdfCourse = 0;

  @override
  void initState() {
    super.initState();
    // Default jumlah soal mengikuti `defaults.quizQuestionCount` dari server.
    final preferred = ref.read(remoteConfigProvider).defaults.quizQuestionCount;
    if (preferred >= 1 && preferred <= 20) {
      _questionCount = preferred;
    }
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _prepareInitialMaterial());
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _setStateIfMounted(VoidCallback fn) {
    if (!_disposed && mounted) setState(fn);
  }

  Future<void> _prepareInitialMaterial() async {
    final id = widget.initialMaterialId;
    if (id == null || _initialHandled) return;
    _initialHandled = true;
    try {
      final material = await ref.read(materialDaoProvider).getById(id);
      if (!mounted) return;
      if (material == null) {
        _setStateIfMounted(
            () => _error = 'Materi tidak ditemukan. Mungkin sudah dihapus.');
        return;
      }
      await _prepareExisting(material);
    } catch (error) {
      _setStateIfMounted(() => _error = 'Gagal memuat materi: $error');
    }
  }

  Future<void> _prepareExisting(StudyMaterial material) async {
    if (_extracting || _generating) return;
    _setStateIfMounted(() {
      _extracting = true;
      _error = null;
      _extractedText = '';
      _preparedMaterialId = null;
      _sourceName = material.namaFile;
    });
    try {
      final text = await QuizGenerator.extractTextFromPdf(material.path);
      if (!mounted) return;
      if (text.length < QuizGenerator.minCharacters) {
        _setStateIfMounted(() {
          _extracting = false;
          _sourceName = null;
          _error = QuizGenerator.shortTextMessage;
        });
        return;
      }
      _setStateIfMounted(() {
        _extracting = false;
        _extractedText = text;
        _preparedMaterialId = material.id;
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

  Future<void> _pickNewPdf() async {
    if (_extracting || _generating) return;
    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: false,
      );
    } catch (error) {
      _setStateIfMounted(
          () => _error = 'Tidak dapat membuka pemilih berkas: $error');
      return;
    }
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.single;
    final path = picked.path;
    if (path == null) {
      _setStateIfMounted(
          () => _error = 'Berkas tidak dapat diakses di perangkat ini.');
      return;
    }
    if (!picked.name.toLowerCase().endsWith('.pdf')) {
      _setStateIfMounted(
          () => _error = 'Hanya berkas PDF yang didukung untuk kuis otomatis.');
      return;
    }
    _setStateIfMounted(() {
      _extracting = true;
      _error = null;
      _extractedText = '';
      _preparedMaterialId = null;
      _sourceName = picked.name;
    });
    try {
      final text = await QuizGenerator.extractTextFromPdf(path);
      if (!mounted) return;
      if (text.length < QuizGenerator.minCharacters) {
        _setStateIfMounted(() {
          _extracting = false;
          _sourceName = null;
          _error = QuizGenerator.shortTextMessage;
        });
        return;
      }
      final material = await ref.read(materialDaoProvider).importPdf(
            sourcePath: path,
            fileName: picked.name,
            size: picked.size,
            courseId: _newPdfCourse == 0 ? null : _newPdfCourse,
          );
      if (!mounted) return;
      invalidateAllData(ref);
      _setStateIfMounted(() {
        _extracting = false;
        _extractedText = text;
        _preparedMaterialId = material.id;
        _sourceName = material.namaFile;
      });
    } catch (error) {
      _setStateIfMounted(() {
        _extracting = false;
        _sourceName = null;
        _error = error is QuizGenerationException
            ? error.message
            : 'Gagal menyiapkan PDF: $error';
      });
    }
  }

  void _resetPreparation() {
    if (_extracting || _generating) return;
    setState(() {
      _extractedText = '';
      _sourceName = null;
      _preparedMaterialId = null;
      _error = null;
    });
  }

  Future<void> _startQuiz() async {
    if (_extracting || _generating || _extractedText.isEmpty) return;
    final targetCount = _questionCount;
    final sourceName = _sourceName;
    final materialId = _preparedMaterialId;
    setState(() {
      _generating = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final useAi = ref.read(remoteConfigProvider).features.aiGeneration;
    final aiService = ref.read(aiServiceProvider);
    final serverStatus = ref.read(serverStatusProvider.notifier);
    try {
      List<QuizQuestion> questions;
      String? infoMessage;

      if (useAi) {
        try {
          final result = await aiService.generateQuiz(
            text: _extractedText,
            count: targetCount,
            title: sourceName,
          );
          questions = result.items;
          serverStatus.markConnected();
          if (!result.usedAi) {
            infoMessage = result.warning ??
                'AI belum dikonfigurasi; kuis dibuat dengan generator lokal.';
          }
        } on AiGenerationException catch (error) {
          if (!error.isOffline) rethrow;
          // Offline-first: keep the quiz feature working with the on-device
          // generator when the AI server cannot be reached.
          serverStatus.markOffline();
          questions = QuizGenerator.generate(
            _extractedText,
            count: targetCount,
          );
          infoMessage =
              '${AiService.offlineMessage} Kuis dibuat dengan generator offline.';
        }
      } else {
        questions = QuizGenerator.generate(_extractedText, count: targetCount);
      }

      final quiz = await ref.read(quizDaoProvider).createQuiz(
            materialId: materialId,
            questions: questions,
          );
      if (!mounted) return;
      invalidateAllData(ref);
      final actualCount = questions.length;
      final title = (sourceName == null || sourceName.isEmpty)
          ? quiz.displayTitle
          : sourceName;
      setState(() {
        _generating = false;
        _extractedText = '';
        _sourceName = null;
        _preparedMaterialId = null;
        _error = null;
      });
      if (infoMessage != null) {
        messenger.showSnackBar(SnackBar(content: Text(infoMessage)));
      }
      if (actualCount < targetCount) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
                'Materi cukup untuk $actualCount soal dari target $targetCount soal.'),
          ),
        );
      }
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => QuizPlayScreen(
              quizId: quiz.id!, title: title, totalSoal: actualCount),
        ),
      );
    } on AiGenerationException catch (error) {
      _setStateIfMounted(() {
        _generating = false;
        _error = error.message;
      });
    } catch (error) {
      _setStateIfMounted(() {
        _generating = false;
        _error = error is QuizGenerationException
            ? error.message
            : 'Gagal membuat kuis: $error';
      });
    }
  }

  Future<void> _deleteQuiz(Quiz quiz) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Kuis?'),
        content: Text(
          'Kuis "${quiz.displayTitle}" beserta soal dan riwayat hasilnya akan dihapus permanen.',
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(quizDaoProvider).deleteQuiz(quiz.id!);
      if (!mounted) return;
      invalidateAllData(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Kuis dihapus')));
    } catch (error) {
      messenger.showSnackBar(
          SnackBar(content: Text('Gagal menghapus kuis: $error')));
    }
  }

  void _openQuiz(Quiz quiz) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuizPlayScreen(
          quizId: quiz.id!,
          title: quiz.displayTitle,
          totalSoal: quiz.totalSoal,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quizEnabled = ref.watch(
      remoteConfigProvider.select((config) => config.features.quizFromPdf),
    );
    if (!quizEnabled) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kuis')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.quiz_outlined,
                  size: 54,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 14),
                Text(
                  'Fitur Kuis Dinonaktifkan',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Pembuatan kuis dari PDF sedang dinonaktifkan oleh '
                  'konfigurasi server. Catatan dan materi tetap bisa dipakai.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
    final materialsAsync = ref.watch(materialsProvider);
    final quizzesAsync = ref.watch(quizzesProvider);
    final effectiveCourse =
        courses.any((c) => c.id == _newPdfCourse) ? _newPdfCourse : 0;
    final busy = _extracting || _generating;

    return Scaffold(
      appBar: AppBar(title: const Text('Kuis')),
      body: RefreshIndicator(
        onRefresh: () async {
          invalidateAllData(ref);
          try {
            await Future.wait<Object?>([
              ref.read(quizzesProvider.future),
              ref.read(materialsProvider.future),
              ref.read(coursesProvider.future),
            ]);
          } catch (_) {
            // Provider watchers render any error state.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 60),
          children: [
            _buildHero(context, theme),
            const SizedBox(height: 22),
            _sectionTitle(theme, 'Buat Kuis Baru'),
            const SizedBox(height: 10),
            _buildConfigCard(
                context, theme, courses, materialsAsync, effectiveCourse, busy),
            const SizedBox(height: 26),
            _sectionTitle(
              theme,
              'Kuis Tersimpan${quizzesAsync.valueOrNull == null ? '' : ' (${quizzesAsync.valueOrNull!.length})'}',
            ),
            const SizedBox(height: 10),
            _buildQuizList(theme, quizzesAsync),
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

  Widget _buildHero(BuildContext context, ThemeData theme) {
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
            child: const Icon(Icons.auto_awesome_rounded,
                color: Colors.white, size: 25),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kuis Otomatis dengan AI',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pilih materi PDF, NoteKu mengekstrak teks di perangkat lalu '
                  'menyusun soal pilihan ganda dengan AI. Saat offline, kuis '
                  'tetap dibuat dengan generator lokal.',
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

  Widget _buildConfigCard(
    BuildContext context,
    ThemeData theme,
    List<Course> courses,
    AsyncValue<List<StudyMaterial>> materialsAsync,
    int effectiveCourse,
    bool busy,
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
          if (_extractedText.isNotEmpty) ...[
            _buildPreparedPanel(context, theme),
            const SizedBox(height: 16),
            Text(
              'Jumlah Soal',
              style: theme.textTheme.labelLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: [
                for (final count
                    in (<int>{5, 10, 15, _questionCount}.toList()..sort()))
                  ButtonSegment(
                    value: count,
                    label: Text('$count Soal'),
                  ),
              ],
              selected: {_questionCount},
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              onSelectionChanged: _generating
                  ? null
                  : (selection) =>
                      setState(() => _questionCount = selection.first),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: busy ? null : _startQuiz,
              icon: _generating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Icon(
                      ref.read(remoteConfigProvider).features.aiGeneration
                          ? Icons.auto_awesome_rounded
                          : Icons.play_arrow_rounded,
                      size: 20,
                    ),
              label: Text(
                _generating
                    ? (ref.read(remoteConfigProvider).features.aiGeneration
                        ? 'AI sedang menyusun soal...'
                        : 'Menyusun soal...')
                    : (ref.read(remoteConfigProvider).features.aiGeneration
                        ? 'Buat Kuis dengan AI'
                        : 'Buat & Mulai Kuis'),
              ),
            ),
          ] else ...[
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'Mata kuliah untuk materi baru (opsional)',
                prefixIcon: const Icon(Icons.menu_book_rounded),
                contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                enabled: !busy,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: effectiveCourse,
                  isExpanded: true,
                  menuMaxHeight: 340,
                  borderRadius: BorderRadius.circular(16),
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _newPdfCourse = value ?? 0),
                  items: [
                    const DropdownMenuItem<int>(
                        value: 0, child: Text('Tanpa Mata Kuliah')),
                    for (final course in courses)
                      DropdownMenuItem<int>(
                        value: course.id,
                        child: Text(course.nama,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : _pickNewPdf,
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
            _buildStoredMaterials(theme, materialsAsync, busy),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: isDark ? 0.18 : 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color:
                        AppColors.red.withValues(alpha: isDark ? 0.35 : 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.error_outline_rounded,
                        size: 18, color: AppColors.red),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFFB91C1C),
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreparedPanel(BuildContext context, ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final preview = _extractedText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final snippet =
        preview.length <= 170 ? preview : '${preview.substring(0, 170)}…';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.green.withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.check_circle_rounded,
                  color: AppColors.green, size: 22),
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
                    '${_extractedText.length} karakter • ${QuizGenerator.countWords(_extractedText)} kata',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _generating ? null : _resetPreparation,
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
    );
  }

  Widget _buildStoredMaterials(
    ThemeData theme,
    AsyncValue<List<StudyMaterial>> materialsAsync,
    bool busy,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    return materialsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4)),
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
              'Belum ada materi tersimpan. Pilih file PDF di atas atau unggah lewat menu Upload Materi.',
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
              _StoredMaterialRow(
                material: material,
                enabled: !busy,
                onTap: () => _prepareExisting(material),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }

  Widget _buildQuizList(ThemeData theme, AsyncValue<List<Quiz>> quizzesAsync) {
    return quizzesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.red),
            const SizedBox(width: 10),
            Expanded(child: Text('Gagal memuat kuis: $error')),
            TextButton(
              onPressed: () => ref.invalidate(quizzesProvider),
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
      data: (quizzes) {
        if (quizzes.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                Icon(Icons.quiz_outlined,
                    size: 34, color: theme.colorScheme.primary),
                const SizedBox(height: 8),
                Text(
                  'Belum ada kuis. Pilih PDF di atas untuk membuat kuis pertamamu!',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < quizzes.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _QuizCard(
                quiz: quizzes[i],
                onTap: () => _openQuiz(quizzes[i]),
                onDelete: () => _deleteQuiz(quizzes[i]),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _StoredMaterialRow extends StatelessWidget {
  const _StoredMaterialRow({
    required this.material,
    required this.enabled,
    required this.onTap,
  });

  final StudyMaterial material;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(14);
    final course = material.courseName;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: isDark ? AppColors.darkInput : AppColors.pastel,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.red.withValues(alpha: isDark ? 0.2 : 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.picture_as_pdf_rounded,
                      color: AppColors.red, size: 18),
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
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${(course == null || course.trim().isEmpty) ? 'Umum' : course} • ${DateFormatter.formatBytes(material.ukuran)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuizCard extends StatelessWidget {
  const _QuizCard(
      {required this.quiz, required this.onTap, required this.onDelete});

  final Quiz quiz;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(20);
    final attempted = quiz.attemptCount > 0;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.lavender,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.soft(AppColors.green,
                          alpha: isDark ? 0.28 : 0.18),
                      AppColors.soft(AppColors.primary,
                          alpha: isDark ? 0.24 : 0.12)
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(Icons.quiz_rounded,
                    color: AppColors.green, size: 23),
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
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${quiz.totalSoal} soal • ${DateFormatter.formatDateTime(quiz.createdAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _pill(
                          theme,
                          isDark,
                          attempted
                              ? 'Terbaik ${quiz.bestScore ?? 0}'
                              : 'Belum dikerjakan',
                          attempted ? AppColors.green : AppColors.orange,
                        ),
                        if (attempted)
                          Text(
                            '${quiz.attemptCount}x dikerjakan',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Opsi kuis',
                icon: Icon(Icons.more_vert_rounded,
                    color: theme.colorScheme.onSurfaceVariant),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                onSelected: (value) {
                  if (value == 'start') {
                    onTap();
                  } else if (value == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'start', child: Text('Mulai Kuis')),
                  PopupMenuItem(value: 'delete', child: Text('Hapus Kuis')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(ThemeData theme, bool isDark, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.soft(color, alpha: isDark ? 0.22 : 0.13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: isDark ? Color.lerp(color, Colors.white, 0.35) : color,
          fontWeight: FontWeight.w700,
          fontSize: 10.5,
        ),
      ),
    );
  }
}
