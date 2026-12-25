import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/note_tile.dart';
import '../../../shared/models/note.dart';
import '../../../shared/providers/app_providers.dart';
import 'note_detail_screen.dart';
import 'note_form_screen.dart';

/// Tab "Catatan": search, course filter and the full notes list.
class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  /// null = all, -1 = uncategorized, > 0 = course id.
  int? _courseFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Note> _applyFilters(List<Note> notes) {
    final query = _query.trim().toLowerCase();
    return notes.where((note) {
      final matchesCourse = _courseFilter == null ||
          (_courseFilter == -1 ? note.courseId == null : note.courseId == _courseFilter);
      if (!matchesCourse) return false;
      if (query.isEmpty) return true;
      return note.title.toLowerCase().contains(query) ||
          note.content.toLowerCase().contains(query);
    }).toList();
  }

  void _openDetail(Note note) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteDetailScreen(noteId: note.id!)),
    );
  }

  Future<void> _openForm({Note? note}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => NoteFormScreen(note: note)),
    );
  }

  Future<void> _delete(Note note) async {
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
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(noteRepositoryProvider).deleteNote(note.id!);
      if (!mounted) return;
      invalidateAllData(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catatan dihapus')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus catatan: $error')),
      );
    }
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _courseFilter = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notesAsync = ref.watch(notesProvider);
    final courses = ref.watch(coursesProvider).valueOrNull ?? const [];
    final notes = notesAsync.valueOrNull;
    final filtered = notes == null ? const <Note>[] : _applyFilters(notes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catatan'),
        actions: [
          if (notes != null)
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${notes.length} catatan',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catatan Baru'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari catatan...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _filterChip(
                  label: 'Semua',
                  selected: _courseFilter == null,
                  onSelected: () => setState(() => _courseFilter = null),
                ),
                for (final course in courses) ...[
                  const SizedBox(width: 8),
                  _filterChip(
                    label: course.nama,
                    color: AppColors.fromHex(course.warna),
                    selected: _courseFilter == course.id,
                    onSelected: () => setState(() => _courseFilter = course.id),
                  ),
                ],
                const SizedBox(width: 8),
                _filterChip(
                  label: 'Umum',
                  selected: _courseFilter == -1,
                  onSelected: () => setState(() => _courseFilter = -1),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: notesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _NotesMessage(
                icon: Icons.error_outline_rounded,
                title: 'Gagal memuat catatan',
                message: '$error',
                actionLabel: 'Coba Lagi',
                onAction: () => ref.invalidate(notesProvider),
              ),
              data: (_) {
                if (notes!.isEmpty) {
                  return _NotesMessage(
                    icon: Icons.note_add_outlined,
                    title: 'Belum ada catatan',
                    message: 'Mulai tulis rangkuman materi pertamamu. Catatan tersimpan offline di perangkat.',
                    actionLabel: 'Tambah Catatan',
                    onAction: () => _openForm(),
                  );
                }
                if (filtered.isEmpty) {
                  return _NotesMessage(
                    icon: Icons.search_off_rounded,
                    title: 'Catatan tidak ditemukan',
                    message: 'Coba kata kunci lain atau hapus filter yang aktif.',
                    actionLabel: 'Reset Pencarian',
                    onAction: _resetFilters,
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(notesProvider);
                    try {
                      await ref.read(notesProvider.future);
                    } catch (_) {
                      // Error state is rendered by the provider watcher above.
                    }
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final note = filtered[index];
                      return NoteTile(
                        note: note,
                        onTap: () => _openDetail(note),
                        onView: () => _openDetail(note),
                        onEdit: () => _openForm(note: note),
                        onDelete: () => _delete(note),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    Color? color,
  }) {
    final theme = Theme.of(context);
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => onSelected(),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (color != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(label),
        ],
      ),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        color: selected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _NotesMessage extends StatelessWidget {
  const _NotesMessage({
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
