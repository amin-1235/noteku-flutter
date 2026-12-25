import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../shared/models/quiz.dart';

/// SQLite access for `Quiz`, `QuizQuestion`, and `QuizResult`.
class QuizDao {
  QuizDao({DatabaseHelper? helper}) : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const String _quizSelect = '''
    SELECT q.id, q.material_id, q.total_soal, q.created_at,
           m.nama_file AS material_name,
           (SELECT MAX(r.skor) FROM QuizResult r WHERE r.quiz_id = q.id) AS best_score,
           (SELECT COUNT(*) FROM QuizResult r WHERE r.quiz_id = q.id) AS attempt_count
    FROM Quiz q
    LEFT JOIN Material m ON m.id = q.material_id
  ''';

  static const String _resultSelect = '''
    SELECT r.id, r.quiz_id, r.skor, r.benar, r.salah, r.durasi_detik,
           r.selesai_at, q.total_soal, q.created_at AS quiz_created_at,
           m.nama_file AS material_name
    FROM QuizResult r
    INNER JOIN Quiz q ON q.id = r.quiz_id
    LEFT JOIN Material m ON m.id = q.material_id
  ''';

  /// Inserts a quiz and all of its questions atomically.
  Future<Quiz> createQuiz({
    required int? materialId,
    required List<QuizQuestion> questions,
  }) async {
    if (questions.isEmpty) {
      throw ArgumentError('Kuis harus memiliki minimal satu soal');
    }
    final db = await _helper.database;
    final now = DateTime.now();
    final quizId = await db.transaction((txn) async {
      final id = await txn.insert('Quiz', {
        'material_id': materialId,
        'total_soal': questions.length,
        'created_at': now.toIso8601String(),
      });
      for (final question in questions) {
        final map = question.toMap()
          ..remove('id')
          ..['quiz_id'] = id
          ..['user_answer'] = null;
        await txn.insert('QuizQuestion', map);
      }
      return id;
    });
    final created = await getQuiz(quizId);
    return created ??
        Quiz(
          id: quizId,
          materialId: materialId,
          totalSoal: questions.length,
          createdAt: now,
        );
  }

  Future<List<Quiz>> getAllQuizzes() async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_quizSelect ORDER BY q.created_at DESC, q.id DESC',
    );
    return rows.map(Quiz.fromMap).toList();
  }

  Future<Quiz?> getQuiz(int id) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_quizSelect WHERE q.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return Quiz.fromMap(rows.first);
  }

  Future<List<QuizQuestion>> getQuestions(int quizId) async {
    final db = await _helper.database;
    final rows = await db.query(
      'QuizQuestion',
      where: 'quiz_id = ?',
      whereArgs: [quizId],
      orderBy: 'id ASC',
    );
    return rows.map(QuizQuestion.fromMap).toList();
  }

  Future<int> updateUserAnswer(int questionId, String? answer) async {
    final db = await _helper.database;
    return db.update(
      'QuizQuestion',
      {'user_answer': answer?.toUpperCase()},
      where: 'id = ?',
      whereArgs: [questionId],
    );
  }

  /// Clears answers so a quiz can be retried from scratch.
  Future<int> resetUserAnswers(int quizId) async {
    final db = await _helper.database;
    return db.update(
      'QuizQuestion',
      {'user_answer': null},
      where: 'quiz_id = ?',
      whereArgs: [quizId],
    );
  }

  Future<int> saveResult({
    required int quizId,
    required int skor,
    required int benar,
    required int salah,
    required int durasiDetik,
  }) async {
    final db = await _helper.database;
    return db.insert('QuizResult', {
      'quiz_id': quizId,
      'skor': skor,
      'benar': benar,
      'salah': salah,
      'durasi_detik': durasiDetik,
      'selesai_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<QuizResult>> getResults() async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_resultSelect ORDER BY r.selesai_at DESC, r.id DESC',
    );
    return rows.map(QuizResult.fromMap).toList();
  }

  Future<QuizResult?> getLatestResult(int quizId) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_resultSelect WHERE r.quiz_id = ? '
      'ORDER BY r.selesai_at DESC, r.id DESC LIMIT 1',
      [quizId],
    );
    if (rows.isEmpty) return null;
    return QuizResult.fromMap(rows.first);
  }

  Future<int> countQuizzes() async {
    final db = await _helper.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM Quiz');
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  /// Deletes a quiz; questions and results are removed by ON DELETE CASCADE.
  Future<int> deleteQuiz(int id) async {
    final db = await _helper.database;
    return db.delete('Quiz', where: 'id = ?', whereArgs: [id]);
  }
}
