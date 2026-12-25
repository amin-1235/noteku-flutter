import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../shared/models/material.dart';

/// SQLite access + local file storage for uploaded learning materials.
class MaterialDao {
  MaterialDao({DatabaseHelper? helper})
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const String _baseSelect = '''
    SELECT m.id, m.course_id, m.nama_file, m.path, m.tipe, m.ukuran,
           m.uploaded_at, c.nama AS course_name, c.warna AS course_color
    FROM Material m
    LEFT JOIN Course c ON c.id = m.course_id
  ''';

  Future<List<StudyMaterial>> getAll() async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect ORDER BY m.uploaded_at DESC, m.id DESC',
    );
    return rows.map(StudyMaterial.fromMap).toList();
  }

  Future<StudyMaterial?> getById(int id) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect WHERE m.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return StudyMaterial.fromMap(rows.first);
  }

  Future<int> insert(StudyMaterial material) async {
    final db = await _helper.database;
    final map = material.toMap()..remove('id');
    return db.insert('Material', map);
  }

  /// Copies the picked PDF into the app's private documents folder and inserts
  /// a `Material` row. The returned object contains the generated id and the
  /// final private path.
  Future<StudyMaterial> importPdf({
    required String sourcePath,
    required String fileName,
    required int size,
    int? courseId,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Berkas PDF tidak ditemukan', sourcePath);
    }

    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory('${documents.path}/materials');
    await directory.create(recursive: true);

    final safeName = fileName
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final finalName = safeName.isEmpty ? 'materi.pdf' : safeName;
    final destination =
        '${directory.path}/${DateTime.now().millisecondsSinceEpoch}_$finalName';

    await source.copy(destination);
    try {
      final material = StudyMaterial(
        courseId: courseId,
        namaFile: fileName,
        path: destination,
        tipe: 'pdf',
        ukuran: size,
        uploadedAt: DateTime.now(),
      );
      final id = await insert(material);
      final created = await getById(id);
      return created ?? material.copyWith(id: id);
    } catch (_) {
      // Roll back the copied file if the database insert fails.
      try {
        final copied = File(destination);
        if (await copied.exists()) await copied.delete();
      } catch (_) {
        // Best-effort cleanup.
      }
      rethrow;
    }
  }

  Future<int> delete(int id) async {
    final db = await _helper.database;
    return db.delete('Material', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> count() async {
    final db = await _helper.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM Material');
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  /// Deletes the private file belonging to [material], ignoring missing files.
  Future<void> deleteFile(StudyMaterial material) async {
    try {
      final file = File(material.path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // A missing or locked file should never block removing the DB record.
    }
  }
}
