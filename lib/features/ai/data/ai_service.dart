import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/remote_config_service.dart';
import '../../../shared/models/quiz.dart';

/// Injectable AI generation client (overridable in tests).
final aiServiceProvider = Provider<AiService>((ref) => AiService());

/// Error raised by the AI endpoint with a user-facing Indonesian message.
class AiGenerationException implements Exception {
  const AiGenerationException(
    this.message, {
    this.isOffline = false,
    this.statusCode,
  });

  final String message;

  /// True when the server could not be reached (network failure/timeout).
  final bool isOffline;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Where the generated items came from.
enum AiGenerationSource { ai, fallback }

/// A flashcard draft produced by the AI endpoint before it is saved locally.
@immutable
class AiFlashcardDraft {
  const AiFlashcardDraft({required this.question, required this.answer});

  final String question;
  final String answer;
}

/// Result of a quiz or flashcard generation request.
@immutable
class AiGenerationResult<T> {
  const AiGenerationResult({
    required this.items,
    required this.source,
    this.model,
    this.warning,
  });

  final List<T> items;
  final AiGenerationSource source;
  final String? model;
  final String? warning;

  bool get usedAi => source == AiGenerationSource.ai;
}

/// Client for `POST /v1/ai/generate`.
///
/// The server proxies an OpenAI-compatible AI provider (configurable through
/// `NOTEKU_AI_*` environment variables) and falls back to its local generator
/// when the provider is not configured. The app also falls back to the
/// on-device quiz generator when this endpoint cannot be reached.
class AiService {
  AiService({
    http.Client? client,
    String baseUrl = apiBaseUrl,
    Duration timeout = const Duration(seconds: 50),
  })  : _client = client ?? http.Client(),
        _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
        _timeout = timeout;

  static const int minCharacters = 200;
  static const int maxCount = 20;
  static const String offlineMessage =
      'Tidak dapat terhubung ke server. Periksa kuota internet.';

  final http.Client _client;
  final String _baseUrl;
  final Duration _timeout;

  /// Generates multiple-choice questions from [text].
  Future<AiGenerationResult<QuizQuestion>> generateQuiz({
    required String text,
    required int count,
    String? title,
    String? course,
  }) async {
    _validateText(text, 'kuis');
    final payload = await _request(
      type: 'quiz',
      text: text,
      count: count,
      title: title,
      course: course,
    );
    final rawItems = payload['items'];
    final items =
        rawItems is List ? _parseQuizItems(rawItems) : const <QuizQuestion>[];
    if (items.isEmpty) {
      throw const AiGenerationException(
        'AI tidak mengembalikan soal yang valid. Silakan coba lagi.',
      );
    }
    return AiGenerationResult<QuizQuestion>(
      items: items.take(_clampCount(count)).toList(),
      source: _parseSource(payload['source']),
      model: _optionalString(payload['model']),
      warning: _optionalString(payload['warning']),
    );
  }

  /// Generates question/answer flashcards from [text].
  Future<AiGenerationResult<AiFlashcardDraft>> generateFlashcards({
    required String text,
    required int count,
    String? title,
    String? course,
  }) async {
    _validateText(text, 'flashcard');
    final payload = await _request(
      type: 'flashcards',
      text: text,
      count: count,
      title: title,
      course: course,
    );
    final rawItems = payload['items'];
    final items = rawItems is List
        ? _parseFlashcardItems(rawItems)
        : const <AiFlashcardDraft>[];
    if (items.isEmpty) {
      throw const AiGenerationException(
        'AI tidak mengembalikan flashcard yang valid. Silakan coba lagi.',
      );
    }
    return AiGenerationResult<AiFlashcardDraft>(
      items: items.take(_clampCount(count)).toList(),
      source: _parseSource(payload['source']),
      model: _optionalString(payload['model']),
      warning: _optionalString(payload['warning']),
    );
  }

  void _validateText(String text, String label) {
    if (text.trim().length < minCharacters) {
      throw AiGenerationException(
        'Materi terlalu pendek. Gunakan PDF berisi teks minimal '
        '$minCharacters karakter untuk membuat $label.',
      );
    }
  }

  int _clampCount(int count) => count.clamp(1, maxCount);

  Future<Map<String, dynamic>> _request({
    required String type,
    required String text,
    required int count,
    String? title,
    String? course,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/ai/generate');
    http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'type': type,
              'text': text,
              'count': _clampCount(count),
              if (title != null && title.trim().isNotEmpty)
                'title': title.trim(),
              if (course != null && course.trim().isNotEmpty)
                'course': course.trim(),
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const AiGenerationException(offlineMessage, isOffline: true);
    } catch (error) {
      debugPrint('AiService: request $uri gagal ($error)');
      throw const AiGenerationException(offlineMessage, isOffline: true);
    }

    Map<String, dynamic>? payload;
    if (response.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        payload = null;
      }
    }

    if (response.statusCode == 200) {
      if (payload == null) {
        throw const AiGenerationException(
            'Respons AI dari server tidak valid.');
      }
      return payload;
    }

    final dynamic rawMessage =
        payload?['message'] ?? payload?['pesan'] ?? payload?['error'];
    if (rawMessage is String && rawMessage.trim().isNotEmpty) {
      throw AiGenerationException(
        rawMessage.trim(),
        statusCode: response.statusCode,
      );
    }
    throw AiGenerationException(
      'Gagal membuat materi dengan AI (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  AiGenerationSource _parseSource(Object? raw) {
    return raw is String && raw.trim().toLowerCase() == 'ai'
        ? AiGenerationSource.ai
        : AiGenerationSource.fallback;
  }

  String? _optionalString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  List<QuizQuestion> _parseQuizItems(List<dynamic> rawItems) {
    final items = <QuizQuestion>[];
    final seenQuestions = <String>{};
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final question = _clean(item['question'] ?? item['pertanyaan'], 500);
      if (question.isEmpty) continue;
      final key = question.toLowerCase();
      if (!seenQuestions.add(key)) continue;

      final options = _readOptions(item);
      if (options == null) continue;
      final correctIndex = _readCorrectIndex(item, options);
      if (correctIndex == null) continue;

      items.add(
        QuizQuestion(
          question: question,
          optionA: options[0],
          optionB: options[1],
          optionC: options[2],
          optionD: options[3],
          correctAnswer: QuizQuestion.letters[correctIndex],
        ),
      );
    }
    return items;
  }

  List<String>? _readOptions(Map<String, dynamic> item) {
    final dynamic rawOptions = item['options'] ?? item['opsi'];
    final List<dynamic> optionList;
    if (rawOptions is List) {
      optionList = rawOptions;
    } else {
      optionList = [
        item['optionA'] ?? item['a'],
        item['optionB'] ?? item['b'],
        item['optionC'] ?? item['c'],
        item['optionD'] ?? item['d'],
      ];
    }
    if (optionList.length != 4) return null;
    final options = optionList.map((option) => _clean(option, 200)).toList();
    if (options.any((option) => option.isEmpty)) return null;
    if (options.map((option) => option.toLowerCase()).toSet().length != 4) {
      return null;
    }
    return options;
  }

  int? _readCorrectIndex(Map<String, dynamic> item, List<String> options) {
    final rawIndex = item['correctIndex'];
    if (rawIndex is num) {
      final index = rawIndex.toInt();
      if (index >= 0 && index < 4) return index;
    }
    final dynamic rawAnswer =
        item['correctAnswer'] ?? item['answer'] ?? item['jawaban'];
    if (rawAnswer is num) {
      final index = rawAnswer.toInt();
      return index >= 0 && index < 4 ? index : null;
    }
    if (rawAnswer is String) {
      final value = rawAnswer.trim();
      final letter = value.toUpperCase();
      if (letter.length == 1 && 'ABCD'.contains(letter)) {
        return letter.codeUnitAt(0) - 'A'.codeUnitAt(0);
      }
      final index = options.indexWhere(
        (option) => option.toLowerCase() == value.toLowerCase(),
      );
      if (index >= 0) return index;
    }
    return null;
  }

  List<AiFlashcardDraft> _parseFlashcardItems(List<dynamic> rawItems) {
    final items = <AiFlashcardDraft>[];
    final seenQuestions = <String>{};
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final question = _clean(
        item['question'] ?? item['pertanyaan'] ?? item['front'],
        300,
      );
      final answer = _clean(
        item['answer'] ?? item['jawaban'] ?? item['back'],
        500,
      );
      if (question.isEmpty || answer.isEmpty) continue;
      if (!seenQuestions.add(question.toLowerCase())) continue;
      items.add(AiFlashcardDraft(question: question, answer: answer));
    }
    return items;
  }

  String _clean(Object? raw, int maxLength) {
    if (raw is! String) return '';
    final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length <= maxLength) return cleaned;
    return cleaned.substring(0, maxLength).trim();
  }
}
