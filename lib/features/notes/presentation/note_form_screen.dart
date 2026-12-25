import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/note.dart';
import '../../../shared/providers/app_providers.dart';

/// Create or edit a note. Pops with `true` after a successful save.
class NoteFormScreen extends ConsumerStatefulWidget {
  const NoteFormScreen({super.key, this.note, this.initialCourseId});

  final Note? note;
  final int? initialCourseId;

  @override
  ConsumerState<NoteFormScreen> createState() => _NoteFormScreenState();
}

class _NoteFormScreenState extends ConsumerState<NoteFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late int _selectedCourse;
  bool _saving = false;

  bool get _isEdit => widget.note != null;

  @override
  void initState() {
    super.initState();
    final note = widget.note;
    _titleController = TextEditingController(text: note?.title ?? '');
    _contentController = TextEditingController(text: note?.content ?? '');
    _selectedCourse = note?.courseId ?? widget.initialCourseId ?? 0;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final courseId = _selectedCourse == 0 ? null : _selectedCourse;
    try {
      final repository = ref.read(noteRepositoryProvider);
      final title = _titleController.text.trim();
      final content = _contentController.text.trim();
      if (_isEdit) {
        await repository.updateNote(
          id: widget.note!.id!,
          title: title,
          content: content,
          courseId: courseId,
          createdAt: widget.note!.createdAt,
        );
      } else {
        await repository.createNote(
          title: title,
          content: content,
          courseId: courseId,
        );
      }
      if (!mounted) return;
      invalidateAllData(ref);
      navigator.pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Catatan berhasil diperbarui' : 'Catatan berhasil disimpan'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text('Gagal menyimpan catatan: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
    final effectiveCourse = courses.any((c) => c.id == _selectedCourse) ? _selectedCourse : 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Catatan' : 'Tambah Catatan'),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            const SizedBox(height: 8),
            TextFormField(
              controller: _titleController,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Judul Catatan',
                hintText: 'Contoh: Normalisasi Database',
                prefixIcon: Icon(Icons.title_rounded),
                counterText: '',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Judul catatan tidak boleh kosong';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Mata Kuliah',
                prefixIcon: Icon(Icons.menu_book_rounded),
                contentPadding: EdgeInsets.fromLTRB(12, 8, 12, 8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: effectiveCourse,
                  isExpanded: true,
                  menuMaxHeight: 340,
                  borderRadius: BorderRadius.circular(16),
                  onChanged: (value) {
                    setState(() => _selectedCourse = value ?? 0);
                  },
                  items: [
                    const DropdownMenuItem<int>(
                      value: 0,
                      child: Text('Tanpa Mata Kuliah'),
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
            const SizedBox(height: 14),
            TextFormField(
              controller: _contentController,
              minLines: 10,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Isi Catatan',
                hintText: 'Tulis materi, rangkuman, atau rumus di sini...',
                alignLabelWithHint: true,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Isi catatan tidak boleh kosong';
                }
                return null;
              },
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Icon(Icons.save_rounded, size: 19),
              label: Text(
                _saving
                    ? 'Menyimpan...'
                    : (_isEdit ? 'Simpan Perubahan' : 'Simpan Catatan'),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              child: const Text('Batal'),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Catatan tersimpan offline di perangkatmu.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
