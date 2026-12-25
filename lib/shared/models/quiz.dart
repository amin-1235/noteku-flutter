/// A generated quiz belonging to an optional material.
class Quiz {
  const Quiz({
    this.id,
    this.materialId,
    required this.totalSoal,
    required this.createdAt,
    this.materialName,
    this.bestScore,
    this.attemptCount = 0,
  });

  final int? id;
  final int? materialId;
  final int totalSoal;
  final DateTime createdAt;

  /// Joined from `Material.nama_file`.
  final String? materialName;
  final int? bestScore;
  final int attemptCount;

  String get displayTitle {
    final name = materialName;
    if (name == null || name.trim().isEmpty) return 'Kuis PDF';
    return name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'material_id': materialId,
      'total_soal': totalSoal,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Quiz.fromMap(Map<String, Object?> map) {
    return Quiz(
      id: (map['id'] as num?)?.toInt(),
      materialId: (map['material_id'] as num?)?.toInt(),
      totalSoal: (map['total_soal'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      materialName: map['material_name'] as String?,
      bestScore: (map['best_score'] as num?)?.toInt(),
      attemptCount: (map['attempt_count'] as num?)?.toInt() ?? 0,
    );
  }

  Quiz copyWith({
    int? id,
    int? materialId,
    int? totalSoal,
    DateTime? createdAt,
    String? materialName,
    int? bestScore,
    int? attemptCount,
  }) {
    return Quiz(
      id: id ?? this.id,
      materialId: materialId ?? this.materialId,
      totalSoal: totalSoal ?? this.totalSoal,
      createdAt: createdAt ?? this.createdAt,
      materialName: materialName ?? this.materialName,
      bestScore: bestScore ?? this.bestScore,
      attemptCount: attemptCount ?? this.attemptCount,
    );
  }
}

/// One multiple-choice question. Answers are stored as letters `A`–`D`.
class QuizQuestion {
  const QuizQuestion({
    this.id,
    this.quizId,
    required this.question,
    required this.optionA,
    required this.optionB,
    required this.optionC,
    required this.optionD,
    required this.correctAnswer,
    this.userAnswer,
  });

  final int? id;
  final int? quizId;
  final String question;
  final String optionA;
  final String optionB;
  final String optionC;
  final String optionD;

  /// One of `A`, `B`, `C`, `D`.
  final String correctAnswer;

  /// One of `A`, `B`, `C`, `D` or `null` when unanswered.
  final String? userAnswer;

  static const List<String> letters = ['A', 'B', 'C', 'D'];

  List<String> get options => [optionA, optionB, optionC, optionD];

  /// Returns the text for a letter, or an empty string when invalid.
  String textFor(String? letter) {
    switch (letter?.toUpperCase()) {
      case 'A':
        return optionA;
      case 'B':
        return optionB;
      case 'C':
        return optionC;
      case 'D':
        return optionD;
      default:
        return '';
    }
  }

  String get correctText => textFor(correctAnswer);
  String get userAnswerText => textFor(userAnswer);

  bool get isCorrect =>
      userAnswer != null &&
      userAnswer!.toUpperCase() == correctAnswer.toUpperCase();

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      if (quizId != null) 'quiz_id': quizId,
      'question': question,
      'option_a': optionA,
      'option_b': optionB,
      'option_c': optionC,
      'option_d': optionD,
      'correct_answer': correctAnswer,
      'user_answer': userAnswer,
    };
  }

  factory QuizQuestion.fromMap(Map<String, Object?> map) {
    return QuizQuestion(
      id: (map['id'] as num?)?.toInt(),
      quizId: (map['quiz_id'] as num?)?.toInt(),
      question: map['question'] as String? ?? '',
      optionA: map['option_a'] as String? ?? '',
      optionB: map['option_b'] as String? ?? '',
      optionC: map['option_c'] as String? ?? '',
      optionD: map['option_d'] as String? ?? '',
      correctAnswer: (map['correct_answer'] as String? ?? 'A').toUpperCase(),
      userAnswer: (map['user_answer'] as String?)?.toUpperCase(),
    );
  }

  QuizQuestion copyWith({
    int? id,
    int? quizId,
    String? question,
    String? optionA,
    String? optionB,
    String? optionC,
    String? optionD,
    String? correctAnswer,
    String? userAnswer,
  }) {
    return QuizQuestion(
      id: id ?? this.id,
      quizId: quizId ?? this.quizId,
      question: question ?? this.question,
      optionA: optionA ?? this.optionA,
      optionB: optionB ?? this.optionB,
      optionC: optionC ?? this.optionC,
      optionD: optionD ?? this.optionD,
      correctAnswer: correctAnswer ?? this.correctAnswer,
      userAnswer: userAnswer ?? this.userAnswer,
    );
  }
}

/// A finished quiz attempt with optional joined quiz/material information.
class QuizResult {
  const QuizResult({
    this.id,
    required this.quizId,
    required this.skor,
    required this.benar,
    required this.salah,
    required this.durasiDetik,
    required this.selesaiAt,
    this.totalSoal,
    this.materialName,
    this.quizCreatedAt,
  });

  final int? id;
  final int quizId;

  /// Score from 0 to 100.
  final int skor;
  final int benar;
  final int salah;
  final int durasiDetik;
  final DateTime selesaiAt;

  /// Joined from `Quiz.total_soal`.
  final int? totalSoal;

  /// Joined from `Material.nama_file`.
  final String? materialName;
  final DateTime? quizCreatedAt;

  String get displayTitle {
    final name = materialName;
    if (name == null || name.trim().isEmpty) return 'Kuis PDF';
    return name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'quiz_id': quizId,
      'skor': skor,
      'benar': benar,
      'salah': salah,
      'durasi_detik': durasiDetik,
      'selesai_at': selesaiAt.toIso8601String(),
    };
  }

  factory QuizResult.fromMap(Map<String, Object?> map) {
    return QuizResult(
      id: (map['id'] as num?)?.toInt(),
      quizId: (map['quiz_id'] as num?)?.toInt() ?? 0,
      skor: (map['skor'] as num?)?.toInt() ?? 0,
      benar: (map['benar'] as num?)?.toInt() ?? 0,
      salah: (map['salah'] as num?)?.toInt() ?? 0,
      durasiDetik: (map['durasi_detik'] as num?)?.toInt() ?? 0,
      selesaiAt: DateTime.tryParse(map['selesai_at'] as String? ?? '') ??
          DateTime.now(),
      totalSoal: (map['total_soal'] as num?)?.toInt(),
      materialName: map['material_name'] as String?,
      quizCreatedAt:
          DateTime.tryParse(map['quiz_created_at'] as String? ?? ''),
    );
  }
}
