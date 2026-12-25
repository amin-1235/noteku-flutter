import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/remote_config_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../shared/models/course.dart';
import '../../../shared/models/material.dart';
import '../../../shared/providers/app_providers.dart';
import '../../quiz/domain/quiz_generator.dart';
import '../../quiz/presentation/quiz_setup_screen.dart';

/// Upload a PDF material, extract its text on-device, and manage saved
/// materials. Can jump straight to the Quiz tab after saving.
class UploadMaterialScreen extends ConsumerStatefulWidget {
  const UploadMaterialScreen({super.key, this.initialCourseId});

  /// Preselects the course when opened from a course detail page.
  final int? initialCourseId;

  @override
  ConsumerState<UploadMaterialScreen> createState() =>
      _UploadMaterialScreenState();
}

class _UploadMaterialScreenState extends ConsumerState<UploadMaterialScreen> {
  bool _picking = false;
  bool _saving = false;
  String? _pickedPath;
  String? _pickedName;
  int _pickedSize = 0;
  String? _preview;
  int _charCount = 0;
  String? _error;
  int _courseValue = 0;

  @override
  void initState() {
    super.initState();
    _courseValue = widget.initialCourseId ?? 0;
  }

  void _resetPicked() {
    _pickedPath = null;
    _pickedName = null;
    _pickedSize = 0;
    _preview = null;
    _charCount = 0;
    _error = null;
  }

  Future<void> _refresh() async {
    ref.invalidate(materialsProvider);
    ref.invalidate(coursesProvider);
    ref.invalidate(dashboardStatsProvider);
    await ref.read(materialsProvider.future);
  }

  Future<void> _pickPdf() async {
    if (_picking || _saving) return;
    setState(() {
      _picking = true;
      _resetPicked();
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: false,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _picking = false);
        return;
      }

      final picked = result.files.single;
      final path = picked.path;
      if (path == null) {
        if (!mounted) return;
        setState(() {
          _picking = false;
          _error = 'Lokasi file tidak dapat diakses. Coba pilih file dari '
              'penyimpanan perangkat.';
        });
        return;
      }

      final bytes = await File(path).readAsBytes();
      final name = picked.name.toLowerCase().endsWith('.pdf')
          ? picked.name
          : '${picked.name}.pdf';
      final normalized = QuizGenerator.normalizeText(
        await QuizGenerator.extractPdfText(bytes),
      );

      if (!mounted) return;
      setState(() {
        _pickedPath = path;
        _pickedName = name;
        _pickedSize = bytes.length;
      });

      if (normalized.isEmpty) {
        setState(() {
          _picking = false;
          _error = 'Teks PDF tidak dapat dibaca. Pastikan PDF berisi teks, '
              'bukan hanya gambar hasil scan.';
        });
        return;
      }

      QuizGenerator.validateText(normalized);
      setState(() {
        _picking = false;
        _preview = normalized;
        _charCount = normalized.length;
        _error = null;
      });
    } on QuizGenerationException catch (error) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = 'Gagal membaca PDF. Pastikan file tidak rusak atau '
            'terkunci kata sandi. ($error)';
      });
    }
  }

  Future<void> _saveMaterial({required bool openQuiz}) async {
    if (_saving || _picking) return;
    final path = _pickedPath;
    final name = _pickedName;
    if (path == null || name == null || _preview == null) return;

    setState(() => _saving = true);
    try {
      final material = await ref.read(materialDaoProvider).importPdf(
            sourcePath: path,
            fileName: name,
            size: _pickedSize,
            courseId: _courseValue == 0 ? null : _courseValue,
          );
      refreshAfterMaterialChange(ref);
      if (!mounted) return;

      if (openQuiz) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => QuizSetupScreen(initialMaterialId: material.id),
          ),
        );
        return;
      }

      setState(() {
        _saving = false;
        _resetPicked();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Materi “${material.namaFile}” berhasil disimpan')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan materi: $error')),
      );
    }
  }

  Future<void> _deleteMaterial(StudyMaterial material) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus materi?'),
        content: Text(
          'Berkas “${material.namaFile}” akan dihapus dari perangkat. Kuis '
          'yang sudah pernah dibuat tetap tersimpan di riwayat.',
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

    final dao = ref.read(materialDaoProvider);
    try {
      await dao.deleteFile(material);
      await dao.delete(material.id!);
      refreshAfterMaterialChange(ref);
      ref.invalidate(quizzesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Materi dihapus')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus materi: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quizEnabled = ref.watch(remoteConfigProvider).features.quizFromPdf;
    final materialsAsync = ref.watch(materialsProvider);
    final materials = materialsAsync.valueOrNull ?? const <StudyMaterial>[];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Upload Materi'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
            children: [
              _buildPickerCard(theme),
              if (_picking) ...[
                const SizedBox(height: 16),
                _buildExtractingCard(theme),
              ],
              if (!_picking && _pickedName != null) ...[
                const SizedBox(height: 16),
                _buildPickedCard(theme, quizEnabled),
              ],
              const SizedBox(height: 26),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Materi Tersimpan',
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
                      '${materials.length} berkas',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (materialsAsync.isLoading && !materialsAsync.hasValue)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (materialsAsync.hasError && !materialsAsync.hasValue)
                _buildEmptyMaterials(
                  theme,
                  icon: Icons.cloud_off_rounded,
                  text:
                      'Gagal memuat materi. Tarik ke bawah untuk mencoba lagi.',
                )
              else if (materials.isEmpty)
                _buildEmptyMaterials(
                  theme,
                  icon: Icons.folder_open_rounded,
                  text: 'Belum ada materi tersimpan. Pilih PDF di atas untuk '
                      'mulai mengumpulkan bahan belajar.',
                )
              else ...[
                for (var i = 0; i < materials.length; i++) ...[
                  _MaterialCard(
                    material: materials[i],
                    onDelete: () => _deleteMaterial(materials[i]),
                  ),
                  if (i != materials.length - 1) const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPickerCard(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.22),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.12),
            theme.colorScheme.surface,
          ],
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.3 : 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.picture_as_pdf_rounded,
              size: 34,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Ubah PDF jadi bahan belajar',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 6),
          Text(
            'Pilih materi kuliah dalam format PDF. NoteKu mengekstrak teksnya '
            'di perangkat untuk membuat kuis otomatis.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _picking || _saving ? null : _pickPdf,
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(_picking ? 'Memproses PDF...' : 'Pilih File PDF'),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Teks diproses lokal, tanpa upload ke server.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExtractingCard(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.6),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              'Membaca dan mengekstrak teks PDF...',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickedCard(ThemeData theme, bool quizEnabled) {
    final isError = _error != null;
    final courses = ref.watch(coursesProvider).valueOrNull ?? const <Course>[];
    final validCourse =
        courses.any((c) => c.id == _courseValue) ? _courseValue : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isError
              ? AppColors.red.withValues(alpha: 0.35)
              : AppColors.green.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: (isError ? AppColors.red : AppColors.pink)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  isError
                      ? Icons.error_outline_rounded
                      : Icons.picture_as_pdf_rounded,
                  color: isError ? AppColors.red : AppColors.pink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _pickedName ?? 'Materi.pdf',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isError
                          ? '${DateFormatter.formatBytes(_pickedSize)} • Gagal diproses'
                          : '${DateFormatter.formatBytes(_pickedSize)} • $_charCount karakter teks',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isError) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _pickPdf,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Pilih PDF Lain'),
              ),
            ),
          ] else ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: validCourse,
              key: ValueKey<int>(validCourse),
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
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pratinjau teks',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _preview ?? '',
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: AppColors.green,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Teks berhasil diekstrak dan siap dijadikan kuis.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (quizEnabled) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed:
                      _saving ? null : () => _saveMaterial(openQuiz: true),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : const Icon(Icons.auto_awesome_rounded, size: 19),
                  label: Text(
                    _saving ? 'Menyimpan...' : 'Simpan & Buat Kuis',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed:
                      _saving ? null : () => _saveMaterial(openQuiz: false),
                  icon: const Icon(Icons.save_alt_rounded, size: 19),
                  label: const Text('Simpan Materi Saja'),
                ),
              ),
            ] else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed:
                      _saving ? null : () => _saveMaterial(openQuiz: false),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : const Icon(Icons.save_alt_rounded, size: 19),
                  label: Text(_saving ? 'Menyimpan...' : 'Simpan Materi'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyMaterials(
    ThemeData theme, {
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(icon, size: 34, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MaterialCard extends StatelessWidget {
  const _MaterialCard({required this.material, required this.onDelete});

  final StudyMaterial material;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = material.courseColor != null
        ? AppColors.fromHex(material.courseColor!)
        : AppColors.primary;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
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
            decoration: BoxDecoration(
              color: AppColors.pink.withValues(alpha: isDark ? 0.22 : 0.11),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.picture_as_pdf_rounded,
              color: AppColors.pink,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  material.namaFile,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        material.courseName ?? 'Umum',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    Text(
                      '${DateFormatter.formatBytes(material.ukuran)} • '
                      '${DateFormatter.formatShort(material.uploadedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Hapus materi',
            icon: const Icon(Icons.delete_outline_rounded, size: 21),
            color: theme.colorScheme.onSurfaceVariant,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
