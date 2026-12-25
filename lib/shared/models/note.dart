/// A study note. [courseName] and [courseColor] are optional joined fields.
class Note {
  const Note({
    this.id,
    required this.title,
    required this.content,
    this.courseId,
    required this.createdAt,
    required this.updatedAt,
    this.courseName,
    this.courseColor,
  });

  final int? id;
  final String title;
  final String content;
  final int? courseId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Joined from `Course.nama` when available.
  final String? courseName;

  /// Joined from `Course.warna` (hex string) when available.
  final String? courseColor;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'content': content,
      'course_id': courseId,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory Note.fromMap(Map<String, Object?> map) {
    return Note(
      id: (map['id'] as num?)?.toInt(),
      title: map['title'] as String? ?? '',
      content: map['content'] as String? ?? '',
      courseId: (map['course_id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ??
          DateTime.now(),
      courseName: map['course_name'] as String?,
      courseColor: map['course_color'] as String?,
    );
  }

  Note copyWith({
    int? id,
    String? title,
    String? content,
    int? courseId,
    bool clearCourse = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? courseName,
    String? courseColor,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      courseId: clearCourse ? null : (courseId ?? this.courseId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      courseName: clearCourse ? null : (courseName ?? this.courseName),
      courseColor: clearCourse ? null : (courseColor ?? this.courseColor),
    );
  }
}
