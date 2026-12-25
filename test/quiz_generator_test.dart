import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/features/quiz/domain/quiz_generator.dart';
import 'package:noteku_app/shared/models/quiz.dart';

const String _materiBasisData = '''
Normalisasi basis data adalah proses mengorganisasi tabel untuk mengurangi duplikasi informasi yang berulang.
Kunci primer berfungsi menjaga keunikan setiap baris pada tabel mahasiswa.
Indeks mempercepat pencarian data ketika tabel memiliki ribuan catatan akademik.
Query terstruktur memungkinkan pengguna menggabungkan beberapa tabel melalui operasi join.
Transaksi menjaga konsistensi data meskipun terjadi kegagalan sistem di tengah proses.
Server basis data menyimpan cadangan berkala agar pemulihan bencana berjalan lancar.
''';

void main() {
  group('QuizGenerator.generate', () {
    test('menolak materi yang terlalu pendek dengan pesan yang jelas', () {
      expect(
        () => QuizGenerator.generate('Materi ini terlalu singkat.'),
        throwsA(
          isA<QuizGenerationException>().having(
            (error) => error.message,
            'message',
            contains('Materi terlalu pendek'),
          ),
        ),
      );
    });

    test('validateText melempar pesan pendek untuk teks di bawah batas', () {
      expect(
        () => QuizGenerator.validateText('Hanya beberapa kata saja.'),
        throwsA(
          isA<QuizGenerationException>().having(
            (error) => error.toString(),
            'toString',
            contains('Materi terlalu pendek'),
          ),
        ),
      );
      expect(
        () => QuizGenerator.validateText(_materiBasisData),
        returnsNormally,
      );
    });

    test('membuat soal pilihan ganda dengan 4 opsi unik dan kunci A-D', () {
      final questions = QuizGenerator.generate(
        _materiBasisData,
        count: 5,
        random: Random(42),
      );

      expect(questions, isNotEmpty);
      expect(questions.length, lessThanOrEqualTo(5));

      for (final question in questions) {
        expect(question.question, contains('____'));
        expect(QuestionLetters.all, contains(question.correctAnswer));

        final options = question.options;
        expect(options.length, 4);
        for (final option in options) {
          expect(option.trim(), isNotEmpty);
        }
        expect(options.toSet().length, 4, reason: 'Opsi harus unik: $options');

        final correctText = question.textFor(question.correctAnswer);
        expect(options, contains(correctText));
        expect(question.isCorrect, isFalse);
      }
    });

    test('menghormati jumlah soal yang diminta (10) untuk materi panjang', () {
      final text = List<String>.filled(12, _materiBasisData).join('\n');
      final questions = QuizGenerator.generate(
        text,
        count: 10,
        random: Random(7),
      );
      expect(questions.length, 10);
    });

    test('menentukan jawaban benar dari kalimat kunci', () {
      final questions = QuizGenerator.generate(
        _materiBasisData,
        count: 3,
        random: Random(1),
      );
      for (final question in questions) {
        final answer = question.textFor(question.correctAnswer);
        expect(answer.trim(), isNotEmpty);
        expect(question.userAnswer, isNull);
        expect(question.userAnswerText, isEmpty);
      }
    });
  });

  group('QuizGenerator.normalize', () {
    test('merapatkan spasi dan baris kosong berlebih', () {
      expect(
        QuizGenerator.normalize('  Halo   dunia\r\n\r\n\r\nIni   uji  '),
        'Halo dunia\n\nIni uji',
      );
    });

    test('countWords menghitung kata yang valid', () {
      expect(QuizGenerator.countWords('Satu dua tiga 123!'), 3);
      expect(QuizGenerator.normalizeText('a  b'), 'a b');
    });
  });

  group('Quiz model', () {
    test('displayTitle membuang ekstensi .pdf', () {
      final quiz = Quiz(
        totalSoal: 5,
        createdAt: DateTime(2026, 12, 24),
        materialName: 'Basis Data.pdf',
      );
      expect(quiz.displayTitle, 'Basis Data');
      expect(
        Quiz(totalSoal: 5, createdAt: DateTime(2026)).displayTitle,
        'Kuis PDF',
      );
    });
  });
}

/// Small helper so expectations above stay readable.
class QuestionLetters {
  static const List<String> all = QuizQuestion.letters;
}
