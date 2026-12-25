/// A course / mata kuliah. [noteCount] and [materialCount] are joined counts.
class Course {
  const Course({
    this.id,
    required this.nama,
    required this.warna,
    required this.createdAt,
    this.noteCount = 0,
    this.materialCount = 0,
  });

  final int? id;
  final String nama;

  /// Hex color string, for example `#7C3AED`.
  final String warna;
  final DateTime createdAt;

  /// Computed by [CourseDao] with a correlated subquery.
  final int noteCount;
  final int materialCount;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'nama': nama,
      'warna': warna,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Course.fromMap(Map<String, Object?> map) {
    return Course(
      id: (map['id'] as num?)?.toInt(),
      nama: map['nama'] as String? ?? '',
      warna: map['warna'] as String? ?? '#7C3AED',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      noteCount: (map['note_count'] as num?)?.toInt() ?? 0,
      materialCount: (map['material_count'] as num?)?.toInt() ?? 0,
    );
  }

  Course copyWith({
    int? id,
    String? nama,
    String? warna,
    DateTime? createdAt,
    int? noteCount,
    int? materialCount,
  }) {
    return Course(
      id: id ?? this.id,
      nama: nama ?? this.nama,
      warna: warna ?? this.warna,
      createdAt: createdAt ?? this.createdAt,
      noteCount: noteCount ?? this.noteCount,
      materialCount: materialCount ?? this.materialCount,
    );
  }
}
