import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../shared/models/note.dart';

/// Raw SQLite access for the `Note` table.
class NoteDao {
  NoteDao({DatabaseHelper? helper}) : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const String _baseSelect = '''
    SELECT n.id, n.title, n.content, n.course_id, n.created_at, n.updated_at,
           c.nama AS course_name, c.warna AS course_color
    FROM Note n
    LEFT JOIN Course c ON c.id = n.course_id
  ''';

  Future<List<Note>> getAll({String search = '', int? courseId}) async {
    final db = await _helper.database;
    final where = <String>[];
    final args = <Object?>[];

    final query = search.trim();
    if (query.isNotEmpty) {
      where.add('(n.title LIKE ? OR n.content LIKE ?)');
      final like = '%$query%';
      args.addAll([like, like]);
    }
    if (courseId != null) {
      where.add('n.course_id = ?');
      args.add(courseId);
    }

    final sql = StringBuffer(_baseSelect);
    if (where.isNotEmpty) sql.write(' WHERE ${where.join(' AND ')}');
    sql.write(' ORDER BY n.updated_at DESC, n.id DESC');

    final rows = await db.rawQuery(sql.toString(), args);
    return rows.map(Note.fromMap).toList();
  }

  Future<List<Note>> getRecent({int limit = 3}) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect ORDER BY n.updated_at DESC, n.id DESC LIMIT ?',
      [limit],
    );
    return rows.map(Note.fromMap).toList();
  }

  Future<Note?> getById(int id) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect WHERE n.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return Note.fromMap(rows.first);
  }

  Future<int> insert(Note note) async {
    final db = await _helper.database;
    final map = note.toMap()..remove('id');
    return db.insert('Note', map);
  }

  Future<int> update(Note note) async {
    final db = await _helper.database;
    final id = note.id;
    if (id == null) {
      throw ArgumentError('Note.id wajib ada untuk update');
    }
    return db.update(
      'Note',
      {
        'title': note.title,
        'content': note.content,
        'course_id': note.courseId,
        'updated_at': note.updatedAt.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> delete(int id) async {
    final db = await _helper.database;
    return db.delete('Note', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> count() async {
    final db = await _helper.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM Note');
    return Sqflite.firstIntValue(rows) ?? 0;
  }
}
