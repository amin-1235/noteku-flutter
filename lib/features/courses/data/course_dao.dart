import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../shared/models/course.dart';

/// SQLite access for the `Course` table, including joined usage counts.
class CourseDao {
  CourseDao({DatabaseHelper? helper}) : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const String _baseSelect = '''
    SELECT c.id, c.nama, c.warna, c.created_at,
      (SELECT COUNT(*) FROM Note n WHERE n.course_id = c.id) AS note_count,
      (SELECT COUNT(*) FROM Material m WHERE m.course_id = c.id) AS material_count
    FROM Course c
  ''';

  Future<List<Course>> getAll() async {
    final db = await _helper.database;
    final rows = await db.rawQuery('$_baseSelect ORDER BY c.id ASC');
    return rows.map(Course.fromMap).toList();
  }

  Future<Course?> getById(int id) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect WHERE c.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return Course.fromMap(rows.first);
  }

  Future<int> insert(Course course) async {
    final db = await _helper.database;
    final map = course.toMap()..remove('id');
    return db.insert('Course', map);
  }

  Future<int> update(Course course) async {
    final db = await _helper.database;
    final id = course.id;
    if (id == null) {
      throw ArgumentError('Course.id wajib ada untuk update');
    }
    return db.update(
      'Course',
      {
        'nama': course.nama,
        'warna': course.warna,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Deleting a course keeps its notes/materials/flashcards/reminders and
  /// clears their `course_id` through `ON DELETE SET NULL`.
  Future<int> delete(int id) async {
    final db = await _helper.database;
    return db.delete('Course', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> count() async {
    final db = await _helper.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM Course');
    return Sqflite.firstIntValue(rows) ?? 0;
  }
}
