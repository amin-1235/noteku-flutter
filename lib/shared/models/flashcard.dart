/// A question/answer flashcard belonging to an optional course.
class Flashcard {
  const Flashcard({
    this.id,
    this.courseId,
    required this.question,
    required this.answer,
    this.courseName,
    this.courseColor,
  });

  final int? id;
  final int? courseId;
  final String question;
  final String answer;
  final String? courseName;
  final String? courseColor;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'course_id': courseId,
      'question': question,
      'answer': answer,
    };
  }

  factory Flashcard.fromMap(Map<String, Object?> map) {
    return Flashcard(
      id: (map['id'] as num?)?.toInt(),
      courseId: (map['course_id'] as num?)?.toInt(),
      question: map['question'] as String? ?? '',
      answer: map['answer'] as String? ?? '',
      courseName: map['course_name'] as String?,
      courseColor: map['course_color'] as String?,
    );
  }

  Flashcard copyWith({
    int? id,
    int? courseId,
    String? question,
    String? answer,
    String? courseName,
    String? courseColor,
  }) {
    return Flashcard(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      question: question ?? this.question,
      answer: answer ?? this.answer,
      courseName: courseName ?? this.courseName,
      courseColor: courseColor ?? this.courseColor,
    );
  }
}
