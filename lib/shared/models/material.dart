/// A stored learning material (currently always a PDF).
///
/// Named `StudyMaterial` to avoid clashing with Flutter's `Material` widget.
class StudyMaterial {
  const StudyMaterial({
    this.id,
    this.courseId,
    required this.namaFile,
    required this.path,
    required this.tipe,
    required this.ukuran,
    required this.uploadedAt,
    this.courseName,
    this.courseColor,
  });

  final int? id;
  final int? courseId;
  final String namaFile;
  final String path;
  final String tipe;
  final int ukuran;
  final DateTime uploadedAt;
  final String? courseName;
  final String? courseColor;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'course_id': courseId,
      'nama_file': namaFile,
      'path': path,
      'tipe': tipe,
      'ukuran': ukuran,
      'uploaded_at': uploadedAt.toIso8601String(),
    };
  }

  factory StudyMaterial.fromMap(Map<String, Object?> map) {
    return StudyMaterial(
      id: (map['id'] as num?)?.toInt(),
      courseId: (map['course_id'] as num?)?.toInt(),
      namaFile: map['nama_file'] as String? ?? 'Materi.pdf',
      path: map['path'] as String? ?? '',
      tipe: map['tipe'] as String? ?? 'pdf',
      ukuran: (map['ukuran'] as num?)?.toInt() ?? 0,
      uploadedAt: DateTime.tryParse(map['uploaded_at'] as String? ?? '') ??
          DateTime.now(),
      courseName: map['course_name'] as String?,
      courseColor: map['course_color'] as String?,
    );
  }

  StudyMaterial copyWith({
    int? id,
    int? courseId,
    String? namaFile,
    String? path,
    String? tipe,
    int? ukuran,
    DateTime? uploadedAt,
    String? courseName,
    String? courseColor,
  }) {
    return StudyMaterial(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      namaFile: namaFile ?? this.namaFile,
      path: path ?? this.path,
      tipe: tipe ?? this.tipe,
      ukuran: ukuran ?? this.ukuran,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      courseName: courseName ?? this.courseName,
      courseColor: courseColor ?? this.courseColor,
    );
  }
}
