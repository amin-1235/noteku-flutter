import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noteku_app/features/ai/data/ai_service.dart';

final String _longText = List.filled(
  20,
  'Fotosintesis mengubah energi cahaya matahari menjadi energi kimia glukosa.',
).join(' ');

void main() {
  test('generateQuiz mengirim payload dan mem-parse respons AI', () async {
    http.Request? captured;
    final service = AiService(
      baseUrl: 'http://api.noteku.test/',
      client: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'source': 'ai',
            'model': 'gpt-4o-mini',
            'warning': null,
            'items': [
              {
                'question': 'Apa fungsi klorofil?',
                'options': [
                  'Menyerap cahaya',
                  'Menyimpan air',
                  'Mengikat nitrogen',
                  'Mengangkut oksigen',
                ],
                'correctIndex': 1,
              },
              {
                'question': 'Di mana fotosintesis terjadi?',
                'optionA': 'Kloroplas',
                'optionB': 'Mitokondria',
                'optionC': 'Ribosom',
                'optionD': 'Nukleus',
                'correctAnswer': 'A',
              },
              {
                // Item tidak valid (opsi duplikat) harus dilewati.
                'question': 'Soal rusak',
                'options': ['Sama', 'Sama', 'Beda', 'Lain'],
                'correctIndex': 0,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await service.generateQuiz(
      text: _longText,
      count: 5,
      title: 'Biologi.pdf',
      course: 'Biologi',
    );

    expect(captured!.method, 'POST');
    expect(captured!.url.toString(), 'http://api.noteku.test/v1/ai/generate');
    final payload = jsonDecode(captured!.body) as Map<String, dynamic>;
    expect(payload['type'], 'quiz');
    expect(payload['text'], _longText);
    expect(payload['count'], 5);
    expect(payload['title'], 'Biologi.pdf');
    expect(payload['course'], 'Biologi');

    expect(result.source, AiGenerationSource.ai);
    expect(result.usedAi, isTrue);
    expect(result.model, 'gpt-4o-mini');
    expect(result.items, hasLength(2));
    expect(result.items.first.question, 'Apa fungsi klorofil?');
    expect(result.items.first.correctAnswer, 'B');
    expect(result.items.first.correctText, 'Menyimpan air');
    expect(result.items.last.correctAnswer, 'A');
    expect(result.items.last.correctText, 'Kloroplas');
  });

  test('generateFlashcards mem-parse respons fallback dan membuang duplikat',
      () async {
    http.Request? captured;
    final service = AiService(
      baseUrl: 'http://api.noteku.test',
      client: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'source': 'fallback',
            'model': null,
            'warning': 'Layanan AI belum dikonfigurasi di server.',
            'items': [
              {
                'question': 'Apa itu fotosintesis?',
                'answer': 'Proses tumbuhan mengubah cahaya menjadi glukosa.',
              },
              {
                'question': 'Apa itu fotosintesis?',
                'answer': 'Duplikat harus dibuang.',
              },
              {
                'question': 'Apa fungsi klorofil?',
                'answer': 'Menyerap energi cahaya.',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await service.generateFlashcards(
      text: _longText,
      count: 5,
    );

    final payload = jsonDecode(captured!.body) as Map<String, dynamic>;
    expect(payload['type'], 'flashcards');
    expect(payload.containsKey('title'), isFalse);
    expect(payload.containsKey('course'), isFalse);
    expect(result.source, AiGenerationSource.fallback);
    expect(result.usedAi, isFalse);
    expect(result.warning, 'Layanan AI belum dikonfigurasi di server.');
    expect(result.items, hasLength(2));
    expect(result.items.last.question, 'Apa fungsi klorofil?');
    expect(result.items.last.answer, 'Menyerap energi cahaya.');
  });

  test('generateQuiz memakai klaim offline persis saat jaringan gagal',
      () async {
    final service = AiService(
      client: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );

    await expectLater(
      service.generateQuiz(text: _longText, count: 5),
      throwsA(
        isA<AiGenerationException>()
            .having((error) => error.isOffline, 'isOffline', isTrue)
            .having(
              (error) => error.message,
              'message',
              'Tidak dapat terhubung ke server. Periksa kuota internet.',
            ),
      ),
    );
  });

  test('materi pendek ditolak tanpa memanggil server', () async {
    var called = false;
    final service = AiService(
      client: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      service.generateFlashcards(text: 'pendek', count: 5),
      throwsA(
        isA<AiGenerationException>().having(
          (error) => error.message,
          'message',
          contains('Materi terlalu pendek'),
        ),
      ),
    );
    expect(called, isFalse);
  });

  test('HTTP error dari server meneruskan pesan dan status code', () async {
    final service = AiService(
      client: MockClient((_) async => http.Response(
            jsonEncode({'message': 'Jenis konten tidak didukung.'}),
            400,
            headers: {'content-type': 'application/json'},
          )),
    );

    await expectLater(
      service.generateQuiz(text: _longText, count: 5),
      throwsA(
        isA<AiGenerationException>()
            .having((error) => error.statusCode, 'statusCode', 400)
            .having((error) => error.isOffline, 'isOffline', isFalse)
            .having(
              (error) => error.message,
              'message',
              'Jenis konten tidak didukung.',
            ),
      ),
    );
  });

  test('respons tanpa item valid menghasilkan pesan yang jelas', () async {
    final service = AiService(
      client: MockClient((_) async => http.Response(
            jsonEncode({'source': 'ai', 'items': []}),
            200,
          )),
    );

    await expectLater(
      service.generateQuiz(text: _longText, count: 5),
      throwsA(
        isA<AiGenerationException>().having(
          (error) => error.message,
          'message',
          contains('tidak mengembalikan soal yang valid'),
        ),
      ),
    );
  });
}
