import '../../../shared/models/note.dart';
import 'note_dao.dart';

/// Application-facing entry point for notes. Validates input and timestamps
/// changes before delegating persistence to [NoteDao].
class NoteRepository {
  NoteRepository({NoteDao? dao}) : _dao = dao ?? NoteDao();

  final NoteDao _dao;

  Future<List<Note>> getNotes({String search = '', int? courseId}) {
    return _dao.getAll(search: search, courseId: courseId);
  }

  Future<List<Note>> getRecentNotes({int limit = 3}) {
    return _dao.getRecent(limit: limit);
  }

  Future<Note?> getNote(int id) => _dao.getById(id);

  Future<Note> createNote({
    required String title,
    required String content,
    int? courseId,
  }) async {
    final cleanTitle = title.trim();
    final cleanContent = content.trim();
    if (cleanTitle.isEmpty) {
      throw ArgumentError('Judul catatan tidak boleh kosong');
    }
    if (cleanContent.isEmpty) {
      throw ArgumentError('Isi catatan tidak boleh kosong');
    }
    final now = DateTime.now();
    final note = Note(
      title: cleanTitle,
      content: cleanContent,
      courseId: courseId,
      createdAt: now,
      updatedAt: now,
    );
    final id = await _dao.insert(note);
    return note.copyWith(id: id);
  }

  Future<Note> updateNote({
    required int id,
    required String title,
    required String content,
    int? courseId,
    DateTime? createdAt,
  }) async {
    final cleanTitle = title.trim();
    final cleanContent = content.trim();
    if (cleanTitle.isEmpty) {
      throw ArgumentError('Judul catatan tidak boleh kosong');
    }
    if (cleanContent.isEmpty) {
      throw ArgumentError('Isi catatan tidak boleh kosong');
    }
    final now = DateTime.now();
    final note = Note(
      id: id,
      title: cleanTitle,
      content: cleanContent,
      courseId: courseId,
      createdAt: createdAt ?? now,
      updatedAt: now,
    );
    await _dao.update(note);
    return note;
  }

  Future<void> deleteNote(int id) async {
    await _dao.delete(id);
  }

  Future<int> countNotes() => _dao.count();
}
