import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/note_tile.dart';
import '../../../shared/models/course.dart';
import '../../../shared/models/material.dart';
import '../../../shared/models/note.dart';
import '../../../shared/providers/app_providers.dart';
import '../../flashcards/presentation/flashcards_screen.dart';
import '../../materials/presentation/upload_material_screen.dart';
import '../../notes/presentation/note_detail_screen.dart';
import '../../notes/presentation/note_form_screen.dart';
import '../../quiz/presentation/quiz_setup_screen.dart';

class _CourseDraft {
  const _CourseDraft({required this.nama, required this.warna});

  final String nama;
  final String warna;
}

/// Tab "Mata Kuliah": list of courses with add / edit / delete.
class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  Future<void> _showForm(BuildContext context, WidgetRef ref, {Course? course}) async {
    final draft = await showModalBottomSheet<_CourseDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CourseFormSheet(course: course),
    );
    if (draft == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dao = ref.read(courseDaoProvider);
      if (course == null) {
        await dao.insert(
          Course(nama: draft.nama, warna: draft.warna, createdAt: DateTime.now()),
        );
      } else {
        await dao.update(course.copyWith(nama: draft.nama, warna: draft.warna));
      }
      invalidateAllData(ref);
      messenger.showSnackBar(
        SnackBar(
          content: Text(course == null ? 'Mata kuliah ditambahkan' : 'Mata kuliah diperbarui'),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal menyimpan mata kuliah: $error')));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Course course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Mata Kuliah?'),
        content: Text(
          'Mata kuliah "${course.nama}" akan dihapus. Catatan, materi, flashcard, dan pengingat yang terkait tetap tersimpan tanpa kategori.',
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
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(courseDaoProvider).delete(course.id!);
      invalidateAllData(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Mata kuliah dihapus')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal menghapus mata kuliah: $error')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final coursesAsync = ref.watch(coursesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mata Kuliah'),
        actions: [
          coursesAsync.maybeWhen(
            data: (courses) => Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${courses.length} mata kuliah',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Mata Kuliah'),
      ),
      body: coursesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _CoursesMessage(
          icon: Icons.error_outline_rounded,
          title: 'Gagal memuat mata kuliah',
          message: '$error',
          actionLabel: 'Coba Lagi',
          onAction: () => ref.invalidate(coursesProvider),
        ),
        data: (courses) {
          if (courses.isEmpty) {
            return _CoursesMessage(
              icon: Icons.menu_book_rounded,
              title: 'Belum ada mata kuliah',
              message: 'Tambahkan mata kuliah untuk mengelompokkan catatan, materi, dan flashcard.',
              actionLabel: 'Tambah Mata Kuliah',
              onAction: () => _showForm(context, ref),
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(coursesProvider);
              try {
                await ref.read(coursesProvider.future);
              } catch (_) {
                // Rendered by the provider watcher above.
              }
            },
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: courses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final course = courses[index];
                return _CourseCard(
                  course: course,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CourseDetailScreen(courseId: course.id!),
                      ),
                    );
                  },
                  onEdit: () => _showForm(context, ref, course: course),
                  onDelete: () => _delete(context, ref, course),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final Course course;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = AppColors.fromHex(course.warna, fallback: AppColors.primary);
    final radius = BorderRadius.circular(20);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.soft(color, alpha: isDark ? 0.22 : 0.13),
              theme.colorScheme.surface,
            ],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: radius,
          border: Border.all(color: color.withValues(alpha: isDark ? 0.28 : 0.20)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.nama,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${course.noteCount} catatan • ${course.materialCount} materi',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opsi mata kuliah',
                  icon: Icon(Icons.more_vert_rounded, color: theme.colorScheme.onSurfaceVariant),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  onSelected: (value) {
                    if (value == 'edit') {
                      onEdit();
                    } else if (value == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Ubah')),
                    PopupMenuItem(value: 'delete', child: Text('Hapus')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseFormSheet extends StatefulWidget {
  const _CourseFormSheet({this.course});

  final Course? course;

  @override
  State<_CourseFormSheet> createState() => _CourseFormSheetState();
}

class _CourseFormSheetState extends State<_CourseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late String _warna;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.course?.nama ?? '');
    _warna = (widget.course?.warna ?? AppColors.toHex(AppColors.primary)).toUpperCase();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      _CourseDraft(nama: _nameController.text.trim(), warna: _warna),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEdit = widget.course != null;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final contentBottom = (bottomInset > safeBottom ? bottomInset : safeBottom) + 20;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, contentBottom),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEdit ? 'Ubah Mata Kuliah' : 'Tambah Mata Kuliah',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Nama Mata Kuliah',
                  hintText: 'Contoh: Basis Data',
                  prefixIcon: Icon(Icons.menu_book_rounded),
                  counterText: '',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Nama mata kuliah tidak boleh kosong';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Warna kategori',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final color in AppColors.coursePalette)
                    _ColorDot(
                      color: color,
                      selected: AppColors.toHex(color).toUpperCase() == _warna,
                      onTap: () => setState(() => _warna = AppColors.toHex(color).toUpperCase()),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_rounded, size: 19),
                label: Text(isEdit ? 'Simpan Perubahan' : 'Tambah Mata Kuliah'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Pilih warna ${AppColors.toHex(color)}',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: selected
                ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3)
                : null,
          ),
          child: selected ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
        ),
      ),
    );
  }
}

class _CoursesMessage extends StatelessWidget {
  const _CoursesMessage({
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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 20, 32, 100),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

/// Detail page of one course: its notes, materials and shortcut actions.
class CourseDetailScreen extends ConsumerWidget {
  const CourseDetailScreen({super.key, required this.courseId});

  final int courseId;

  Course? _findCourse(List<Course> courses) {
    for (final course in courses) {
      if (course.id == courseId) return course;
    }
    return null;
  }

  Future<void> _editCourse(BuildContext context, WidgetRef ref, Course course) async {
    final draft = await showModalBottomSheet<_CourseDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CourseFormSheet(course: course),
    );
    if (draft == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(courseDaoProvider)
          .update(course.copyWith(nama: draft.nama, warna: draft.warna));
      invalidateAllData(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Mata kuliah diperbarui')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal memperbarui mata kuliah: $error')));
    }
  }

  Future<void> _deleteCourse(BuildContext context, WidgetRef ref, Course course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Mata Kuliah?'),
        content: Text(
          'Mata kuliah "${course.nama}" akan dihapus. Catatan, materi, flashcard, dan pengingat yang terkait tetap tersimpan tanpa kategori.',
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
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(courseDaoProvider).delete(course.id!);
      invalidateAllData(ref);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Mata kuliah dihapus')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal menghapus mata kuliah: $error')));
    }
  }

  Future<void> _deleteNote(BuildContext context, WidgetRef ref, Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Catatan?'),
        content: Text('Catatan "${note.title}" akan dihapus permanen dari perangkat ini.'),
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
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(noteRepositoryProvider).deleteNote(note.id!);
      invalidateAllData(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Catatan dihapus')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal menghapus catatan: $error')));
    }
  }

  Future<void> _deleteMaterial(
    BuildContext context,
    WidgetRef ref,
    StudyMaterial material,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Materi?'),
        content: Text(
          'Materi "${material.namaFile}" beserta salinan berkasnya di perangkat akan dihapus. Kuis yang pernah dibuat tetap tersimpan.',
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
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dao = ref.read(materialDaoProvider);
      await dao.delete(material.id!);
      await dao.deleteFile(material);
      invalidateAllData(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Materi dihapus')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal menghapus materi: $error')));
    }
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final coursesAsync = ref.watch(coursesProvider);
    final courses = coursesAsync.valueOrNull;
    final course = courses == null ? null : _findCourse(courses);
    final allNotes = ref.watch(notesProvider).valueOrNull ?? const <Note>[];
    final allMaterials = ref.watch(materialsProvider).valueOrNull ?? const <StudyMaterial>[];
    final allCards = ref.watch(flashcardsProvider).valueOrNull ?? const [];
    final notes = allNotes.where((n) => n.courseId == courseId).toList();
    final materials = allMaterials.where((m) => m.courseId == courseId).toList();
    final flashcardCount = allCards.where((c) => c.courseId == courseId).length;

    if (course == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mata Kuliah')),
        body: coursesAsync.isLoading
            ? const Center(child: CircularProgressIndicator())
            : _CoursesMessage(
                icon: Icons.search_off_rounded,
                title: 'Mata kuliah tidak ditemukan',
                message: 'Mata kuliah ini mungkin sudah dihapus.',
                actionLabel: 'Kembali',
                onAction: () => Navigator.of(context).maybePop(),
              ),
      );
    }

    final color = AppColors.fromHex(course.warna, fallback: AppColors.primary);
    final accent = isDark ? Color.lerp(color, Colors.white, 0.35)! : color;

    return Scaffold(
      appBar: AppBar(
        title: Text(course.nama, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Ubah mata kuliah',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _editCourse(context, ref, course),
          ),
          IconButton(
            tooltip: 'Hapus mata kuliah',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _deleteCourse(context, ref, course),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          invalidateAllData(ref);
          try {
            await Future.wait<Object?>([
              ref.read(coursesProvider.future),
              ref.read(notesProvider.future),
              ref.read(materialsProvider.future),
              ref.read(flashcardsProvider.future),
            ]);
          } catch (_) {
            // Section errors are shown through provider values.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.soft(color, alpha: isDark ? 0.26 : 0.16),
                    AppColors.soft(color, alpha: isDark ? 0.08 : 0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: color.withValues(alpha: isDark ? 0.3 : 0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(17),
                          boxShadow: [
                            BoxShadow(
                              color: color.withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.nama,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${notes.length} catatan • ${materials.length} materi • $flashcardCount flashcard',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _HeaderAction(
                        icon: Icons.edit_note_rounded,
                        label: 'Catatan',
                        color: accent,
                        borderColor: color.withValues(alpha: 0.35),
                        onTap: () => _push(context, NoteFormScreen(initialCourseId: course.id)),
                      ),
                      _HeaderAction(
                        icon: Icons.upload_file_rounded,
                        label: 'Materi',
                        color: accent,
                        borderColor: color.withValues(alpha: 0.35),
                        onTap: () => _push(context, UploadMaterialScreen(initialCourseId: course.id)),
                      ),
                      _HeaderAction(
                        icon: Icons.style_rounded,
                        label: 'Flashcard',
                        color: accent,
                        borderColor: color.withValues(alpha: 0.35),
                        onTap: () => _push(
                          context,
                          FlashcardsScreen(
                            initialCourseId: course.id,
                            initialCourseName: course.nama,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Catatan (${notes.length})',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _push(context, NoteFormScreen(initialCourseId: course.id)),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (notes.isEmpty)
              const _EmptyHint(text: 'Belum ada catatan untuk mata kuliah ini.')
            else
              for (var i = 0; i < notes.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                NoteTile(
                  note: notes[i],
                  onTap: () => _push(context, NoteDetailScreen(noteId: notes[i].id!)),
                  onView: () => _push(context, NoteDetailScreen(noteId: notes[i].id!)),
                  onEdit: () => _push(context, NoteFormScreen(note: notes[i])),
                  onDelete: () => _deleteNote(context, ref, notes[i]),
                ),
              ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Materi (${materials.length})',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _push(context, UploadMaterialScreen(initialCourseId: course.id)),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Upload'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (materials.isEmpty)
              const _EmptyHint(
                text: 'Belum ada materi. Unggah PDF agar bisa diubah menjadi kuis otomatis.',
              )
            else
              for (var i = 0; i < materials.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _MaterialTile(
                  material: materials[i],
                  onQuiz: materials[i].id == null
                      ? null
                      : () => _push(context, QuizSetupScreen(initialMaterialId: materials[i].id)),
                  onDelete: () => _deleteMaterial(context, ref, materials[i]),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.borderColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        visualDensity: VisualDensity.compact,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
      ),
    );
  }
}

class _MaterialTile extends StatelessWidget {
  const _MaterialTile({required this.material, required this.onQuiz, required this.onDelete});

  final StudyMaterial material;
  final VoidCallback? onQuiz;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : AppColors.lavender,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.red.withValues(alpha: isDark ? 0.22 : 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.red, size: 22),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  material.namaFile,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${DateFormatter.formatBytes(material.ukuran)} • ${DateFormatter.formatDate(material.uploadedAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Buat kuis dari materi ini',
            onPressed: onQuiz,
            icon: Icon(Icons.quiz_rounded, color: theme.colorScheme.primary, size: 21),
          ),
          IconButton(
            tooltip: 'Hapus materi',
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline_rounded, color: theme.colorScheme.onSurfaceVariant, size: 21),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
    );
  }
}
