import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../shared/models/flashcard.dart';

/// SQLite access for the `Flashcard` table.
class FlashcardDao {
  FlashcardDao({DatabaseHelper? helper})
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const String _baseSelect = '''
    SELECT f.id, f.course_id, f.question, f.answer,
           c.nama AS course_name, c.warna AS course_color
    FROM Flashcard f
    LEFT JOIN Course c ON c.id = f.course_id
  ''';

  Future<List<Flashcard>> getAll({int? courseId}) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      courseId == null
          ? '$_baseSelect ORDER BY f.id DESC'
          : '$_baseSelect WHERE f.course_id = ? ORDER BY f.id DESC',
      courseId == null ? null : [courseId],
    );
    return rows.map(Flashcard.fromMap).toList();
  }

  Future<Flashcard?> getById(int id) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect WHERE f.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return Flashcard.fromMap(rows.first);
  }

  Future<int> insert(Flashcard flashcard) async {
    final db = await _helper.database;
    final map = flashcard.toMap()..remove('id');
    return db.insert('Flashcard', map);
  }

  Future<int> update(Flashcard flashcard) async {
    final db = await _helper.database;
    final id = flashcard.id;
    if (id == null) {
      throw ArgumentError('Flashcard.id wajib ada untuk update');
    }
    return db.update(
      'Flashcard',
      {
        'course_id': flashcard.courseId,
        'question': flashcard.question,
        'answer': flashcard.answer,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> delete(int id) async {
    final db = await _helper.database;
    return db.delete('Flashcard', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> count() async {
    final db = await _helper.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM Flashcard');
    return Sqflite.firstIntValue(rows) ?? 0;
  }
}
