import 'dart:io';
import 'dart:math';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../shared/models/quiz.dart';

/// Thrown when a PDF cannot be read or its text is too short for a quiz.
class QuizGenerationException implements Exception {
  const QuizGenerationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Offline quiz generator: extracts text from PDFs with Syncfusion and turns
/// key sentences into multiple-choice cloze questions with 4 options.
class QuizGenerator {
  QuizGenerator._();

  /// Minimum extracted text length before any question can be generated.
  static const int minCharacters = 200;

  /// User-facing message required by the specification for short materials.
  static const String shortTextMessage =
      'Materi terlalu pendek. Gunakan PDF berisi teks minimal $minCharacters karakter untuk membuat kuis.';

  static const int _minSentenceLength = 45;
  static const int _maxSentenceLength = 300;
  static const int _minSentenceWords = 7;

  static const Set<String> _stopwords = {
    'yang', 'dan', 'di', 'ke', 'dari', 'untuk', 'dengan', 'pada', 'dalam',
    'adalah', 'merupakan', 'atau', 'sebagai', 'oleh', 'karena', 'jika',
    'maka', 'dapat', 'akan', 'tidak', 'bukan', 'ini', 'itu', 'tersebut',
    'juga', 'sudah', 'telah', 'secara', 'agar', 'supaya', 'sehingga',
    'sangat', 'lebih', 'paling', 'setiap', 'antara', 'melalui', 'tentang',
    'serta', 'tanpa', 'bagi', 'para', 'sang', 'si', 'kami', 'kita', 'mereka',
    'dia', 'ia', 'anda', 'saya', 'kamu', 'nya', 'pun', 'lah', 'kah', 'ada',
    'adanya', 'ialah', 'yaitu', 'misalnya', 'contoh', 'harus', 'boleh',
    'hanya', 'masih', 'belum', 'sedang', 'ketika', 'saat', 'setelah',
    'sebelum', 'namun', 'tetapi', 'tapi', 'melainkan', 'sedangkan', 'bahkan',
    'maupun', 'baik', 'guna', 'demi', 'atas', 'bawah', 'depan', 'belakang',
    'samping', 'luar', 'sekitar', 'selama', 'sejak', 'hingga', 'sampai',
    'terhadap', 'mengenai', 'pernah', 'selalu', 'sering', 'jarang',
    'mungkin', 'tentu', 'pasti', 'terlalu', 'cukup', 'agak', 'kurang',
    'demikian', 'begitu', 'seperti', 'bagai', 'layak', 'proses', 'cara',
    'hal', 'bentuk', 'jenis', 'bagian', 'contohnya', 'adapun', 'terdiri',
    'disebut', 'dilakukan', 'digunakan', 'memiliki', 'mempunyai', 'membuat',
    'dll', 'dsb', 'dst', 'the', 'and', 'of', 'to', 'in', 'is', 'are', 'was',
    'were', 'be', 'been', 'for', 'on', 'with', 'as', 'by', 'at', 'from',
    'that', 'this', 'these', 'those', 'it', 'its', 'an', 'or', 'not', 'can',
    'may', 'will', 'shall', 'should', 'would', 'could', 'has', 'have', 'had',
    'do', 'does', 'did', 'but', 'if', 'then', 'than', 'so', 'such', 'which',
    'who', 'whom', 'whose', 'where', 'when', 'while', 'also', 'into', 'about',
    'over', 'under', 'between', 'among', 'through', 'during', 'before',
    'after', 'above', 'below', 'up', 'down', 'out', 'off', 'again', 'further',
    'once', 'here', 'there', 'all', 'any', 'both', 'each', 'few', 'more',
    'most', 'other', 'some', 'only', 'own', 'same', 'too', 'very', 'just',
    'now', 'use', 'used', 'using', 'one', 'two', 'three',
  };

  static final RegExp _tokenPattern = RegExp(r"[A-Za-z][A-Za-z0-9'’-]*");
  static final RegExp _bulletPattern = RegExp(r'^\s*(?:[•▪◦●○■□◆◇\-–—*]+|\d{1,2}[.)])\s*');

  /// Extracts and normalizes all text from PDF [bytes] on the device.
  static Future<String> extractPdfText(List<int> bytes) async {
    if (bytes.isEmpty) {
      throw const QuizGenerationException(
        'Berkas PDF kosong atau tidak dapat dibaca.',
      );
    }
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      final buffer = StringBuffer();
      final pages = document.pages.count;
      for (var page = 0; page < pages; page++) {
        final text = extractor.extractText(
          startPageIndex: page,
          endPageIndex: page,
        );
        if (text.trim().isNotEmpty) {
          buffer.writeln(text);
          buffer.writeln();
        }
      }
      return normalize(buffer.toString());
    } catch (error) {
      throw const QuizGenerationException(
        'Gagal membaca teks dari PDF. Pastikan berkas tidak rusak atau terenkripsi.',
      );
    } finally {
      document?.dispose();
    }
  }

  /// Alias kept for screens that normalize text before validating it.
  static String normalizeText(String text) => normalize(text);

  /// Throws [QuizGenerationException] when [text] is too short for a quiz.
  static void validateText(String text) {
    if (normalize(text).length < minCharacters) {
      throw const QuizGenerationException(shortTextMessage);
    }
  }

  /// Extracts and normalizes all text from the PDF at [path] on the device.
  static Future<String> extractTextFromPdf(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const QuizGenerationException('Berkas PDF tidak ditemukan di perangkat.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const QuizGenerationException('Berkas PDF kosong atau tidak dapat dibaca.');
    }
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      final buffer = StringBuffer();
      final pages = document.pages.count;
      for (var page = 0; page < pages; page++) {
        final text = extractor.extractText(startPageIndex: page, endPageIndex: page);
        if (text.trim().isNotEmpty) {
          buffer.writeln(text);
          buffer.writeln();
        }
      }
      return normalize(buffer.toString());
    } catch (error) {
      throw const QuizGenerationException(
        'Gagal membaca teks dari PDF. Pastikan berkas tidak rusak atau terenkripsi.',
      );
    } finally {
      document?.dispose();
    }
  }

  /// Collapses noisy PDF whitespace into readable paragraphs.
  static String normalize(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u00A0', ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static int countWords(String text) {
    return _tokenPattern.allMatches(text).length;
  }

  /// Generates up to [count] multiple-choice questions from [rawText].
  ///
  /// Throws [QuizGenerationException] when the text is shorter than
  /// [minCharacters] or no usable sentence/options can be produced.
  static List<QuizQuestion> generate(
    String rawText, {
    int count = 5,
    Random? random,
  }) {
    final text = normalize(rawText);
    if (text.length < minCharacters) {
      throw const QuizGenerationException(shortTextMessage);
    }
    if (count < 1) {
      throw const QuizGenerationException('Jumlah soal harus minimal 1.');
    }
    final rng = random ?? Random();
    final sentences = _extractSentences(text);
    if (sentences.isEmpty) {
      throw const QuizGenerationException(
        'Materi terlalu pendek atau tidak memiliki kalimat yang bisa dijadikan soal.',
      );
    }

    // Document frequency per lowercase token (used for candidate scoring).
    final docFreq = <String, int>{};
    for (final sentence in sentences) {
      final unique = _tokens(sentence).map((t) => t.toLowerCase()).toSet();
      for (final token in unique) {
        docFreq[token] = (docFreq[token] ?? 0) + 1;
      }
    }

    // Global term pool for distractors (original casing preserved).
    final termPool = <String, String>{};
    final candidatesPerSentence = <List<_Candidate>>[];
    for (final sentence in sentences) {
      final matches = _tokenPattern.allMatches(sentence).toList();
      final candidates = <_Candidate>[];
      final seen = <String>{};
      for (var i = 0; i < matches.length; i++) {
        final word = matches[i].group(0)!;
        final lower = word.toLowerCase();
        if (!seen.add(lower)) continue;
        final term = lower.replaceAll(RegExp(r"[’']s$"), '');
        if (!_isGoodTerm(term)) continue;
        final frequency = docFreq[lower] ?? 1;
        if (sentences.length >= 6 && frequency > sentences.length * 0.5) continue;
        termPool.putIfAbsent(lower, () => word);
        var score = term.length.clamp(4, 14) * 2;
        if (term.length > 18) score -= 8;
        if (RegExp(r'[0-9]').hasMatch(word)) score += 3;
        if (i > 0 && _isCapitalized(word)) score += 2;
        if (frequency >= 2 && frequency <= 8) score += 2;
        if (i == 0) score -= 2;
        candidates.add(_Candidate(word: word, score: score, index: i));
      }
      candidates.sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        return a.word.toLowerCase().compareTo(b.word.toLowerCase());
      });
      candidatesPerSentence.add(candidates);
    }

    final pool = termPool.values.toList()..sort();
    if (pool.length < 4) {
      throw const QuizGenerationException(
        'Materi terlalu pendek atau kosakatanya terlalu terbatas untuk membuat pilihan ganda.',
      );
    }

    final order = List<int>.generate(sentences.length, (i) => i)..shuffle(rng);
    final usedPerSentence = List<int>.generate(sentences.length, (_) => 0);
    final questions = <QuizQuestion>[];

    // Round-robin passes: first the best candidate of every sentence, then
    // second/third candidates, until [count] questions are reached.
    for (var pass = 0; pass < 3 && questions.length < count; pass++) {
      for (final index in order) {
        if (questions.length >= count) break;
        final sentence = sentences[index];
        final candidates = candidatesPerSentence[index];
        while (usedPerSentence[index] < candidates.length &&
            usedPerSentence[index] <= pass) {
          final candidate = candidates[usedPerSentence[index]++];
          final question = _buildQuestion(
            sentence: sentence,
            candidate: candidate,
            pool: pool,
            sentenceTokens: _tokens(sentence).map((t) => t.toLowerCase()).toSet(),
            random: rng,
          );
          if (question != null) {
            questions.add(question);
            break;
          }
        }
      }
    }

    if (questions.isEmpty) {
      throw const QuizGenerationException(
        'Materi terlalu pendek atau kalimatnya tidak cukup jelas untuk dijadikan soal pilihan ganda.',
      );
    }
    return questions;
  }

  static QuizQuestion? _buildQuestion({
    required String sentence,
    required _Candidate candidate,
    required List<String> pool,
    required Set<String> sentenceTokens,
    required Random random,
  }) {
    final word = candidate.word;
    final lower = word.toLowerCase();
    final answer = _displayTerm(word);

    // Distractors: terms from other parts of the document that do not appear
    // in this sentence and are not too similar to the answer.
    final distractors = <String>[];
    final answerLower = answer.toLowerCase();
    for (final raw in pool) {
      final term = raw;
      final termLower = term.toLowerCase();
      if (termLower == lower || sentenceTokens.contains(termLower)) continue;
      if (termLower == answerLower || termLower.contains(answerLower) || answerLower.contains(termLower)) {
        continue;
      }
      final display = _displayTerm(term);
      if (distractors.any((d) => d.toLowerCase() == display.toLowerCase())) continue;
      distractors.add(display);
    }
    if (distractors.length < 3) return null;
    distractors.sort((a, b) {
      final byLength = (a.length - answer.length).abs().compareTo((b.length - answer.length).abs());
      if (byLength != 0) return byLength;
      return a.toLowerCase().compareTo(b.toLowerCase());
    });
    final picked = <String>[];
    for (final distractor in distractors) {
      if (picked.length == 3) break;
      final first = distractor[0].toLowerCase();
      // Prefer different initials so options do not look repetitive.
      final sameInitial = picked.any((p) => p[0].toLowerCase() == first);
      if (!sameInitial) picked.add(distractor);
    }
    for (final distractor in distractors) {
      if (picked.length == 3) break;
      if (!picked.contains(distractor)) picked.add(distractor);
    }
    if (picked.length < 3) return null;

    final blankPattern = RegExp(
      '(?<![A-Za-z0-9])${RegExp.escape(word)}(?![A-Za-z0-9])',
      caseSensitive: false,
    );
    final cloze = sentence.replaceAll(blankPattern, '____').trim();
    if (!cloze.contains('____') || cloze == sentence) return null;

    final options = <String>[answer, ...picked];
    options.shuffle(random);
    final correctIndex = options.indexOf(answer);
    return QuizQuestion(
      question: 'Lengkapi pernyataan berikut:\n"$cloze"',
      optionA: options[0],
      optionB: options[1],
      optionC: options[2],
      optionD: options[3],
      correctAnswer: QuizQuestion.letters[correctIndex],
    );
  }

  static List<String> _extractSentences(String text) {
    final lines = <String>[];
    for (final rawLine in text.split('\n')) {
      var line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.length <= 60 && line == line.toUpperCase() && RegExp(r'[A-Z]').hasMatch(line)) {
        // Skip ALL CAPS headings.
        continue;
      }
      line = line.replaceFirst(_bulletPattern, '').trim();
      if (line.isNotEmpty) lines.add(line);
    }
    final joined = lines.join('\n');
    final parts = joined.split(RegExp(r'(?<=[.!?])\s+|\n+'));
    final result = <String>[];
    for (final part in parts) {
      var sentence = part.replaceAll(RegExp(r'\s+'), ' ').trim();
      sentence = sentence.replaceFirst(_bulletPattern, '').trim();
      if (sentence.length < _minSentenceLength || sentence.length > _maxSentenceLength) {
        continue;
      }
      final words = _tokenPattern.allMatches(sentence).length;
      if (words < _minSentenceWords) continue;
      final letters = RegExp(r'[A-Za-z]').allMatches(sentence).length;
      if (letters < sentence.length * 0.55) continue;
      if (sentence.toLowerCase().startsWith('daftar pustaka')) continue;
      result.add(sentence);
    }
    return result;
  }

  static List<String> _tokens(String text) {
    return _tokenPattern.allMatches(text).map((m) => m.group(0)!).toList();
  }

  static bool _isGoodTerm(String word) {
    if (word.length < 4 || word.length > 24) return false;
    if (_stopwords.contains(word)) return false;
    if (RegExp(r'^\d+$').hasMatch(word)) return false;
    // Reject words that are mostly repeated characters or vowel-less noise.
    if (!RegExp(r'[aeiouAEIOU]').hasMatch(word)) return false;
    return true;
  }

  static bool _isCapitalized(String word) {
    if (word.isEmpty) return false;
    final first = word[0];
    return first == first.toUpperCase() && first != first.toLowerCase();
  }

  /// Keeps acronyms/technical tokens (1NF, TCP/IP) but lowercases plain words.
  static String _displayTerm(String word) {
    final trimmed = word.replaceAll(RegExp(r"^[^A-Za-z0-9]+|[^A-Za-z0-9]+$"), '');
    if (trimmed.isEmpty) return word;
    final hasInnerUpper = trimmed.length > 1 && trimmed.substring(1).contains(RegExp(r'[A-Z]'));
    if (hasInnerUpper || RegExp(r'\d').hasMatch(trimmed)) return trimmed;
    return trimmed.toLowerCase();
  }
}

class _Candidate {
  const _Candidate({required this.word, required this.score, required this.index});

  final String word;
  final int score;
  final int index;
}
