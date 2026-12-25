'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  AiError,
  fallbackFlashcards,
  fallbackQuiz,
  generateStudyItems,
  getAiConfig,
  getAiStatus,
  normalizeFlashcardItems,
  normalizeQuizItems,
  parseJsonPayload,
} = require('../lib/ai.js');

const MATERI = `
Normalisasi basis data adalah proses mengorganisasi tabel untuk mengurangi duplikasi informasi yang berulang.
Kunci primer berfungsi menjaga keunikan setiap baris pada tabel mahasiswa.
Indeks mempercepat pencarian data ketika tabel memiliki ribuan catatan akademik.
Query terstruktur memungkinkan pengguna menggabungkan beberapa tabel melalui operasi join.
Transaksi menjaga konsistensi data meskipun terjadi kegagalan sistem di tengah proses.
Server basis data menyimpan cadangan berkala agar pemulihan bencana berjalan lancar.
`.trim();

test('fallbackQuiz menghasilkan soal pilihan ganda 4 opsi unik', () => {
  const items = fallbackQuiz(MATERI, 5);
  assert.ok(items.length > 0);
  assert.ok(items.length <= 5);
  for (const item of items) {
    assert.match(item.question, /____/);
    const options = [item.optionA, item.optionB, item.optionC, item.optionD];
    assert.equal(options.length, 4);
    assert.equal(new Set(options.map((o) => o.toLowerCase())).size, 4);
    assert.ok(['A', 'B', 'C', 'D'].includes(item.correctAnswer));
    assert.ok(options.includes(item[`option${item.correctAnswer}`]));
  }
});

test('fallbackFlashcards membuat kartu tanya-jawab dari definisi', () => {
  const cards = fallbackFlashcards(MATERI, 5);
  assert.ok(cards.length > 0);
  assert.ok(cards.length <= 5);
  for (const card of cards) {
    assert.ok(card.question.length > 0);
    assert.ok(card.answer.length > 0);
  }
  assert.ok(
    cards.some((card) =>
      /Apa yang dimaksud dengan normalisasi basis data\?/i.test(card.question),
    ),
  );
});

test('generateStudyItems menolak materi pendek dengan AiError 400', async () => {
  await assert.rejects(
    () => generateStudyItems({ type: 'quiz', text: 'Terlalu pendek.' }),
    (error) => error instanceof AiError && error.statusCode === 400,
  );
  await assert.rejects(
    () => generateStudyItems({ type: 'flashcards', text: 'x'.repeat(199) }),
    (error) => error instanceof AiError && error.statusCode === 400,
  );
  await assert.rejects(
    () => generateStudyItems({ type: 'lain', text: MATERI }),
    (error) => error instanceof AiError && error.statusCode === 400,
  );
});

test('generateStudyItems memakai fallback saat AI belum dikonfigurasi', async () => {
  const result = await generateStudyItems({
    type: 'quiz',
    text: MATERI,
    count: 3,
    env: {},
  });
  assert.equal(result.source, 'fallback');
  assert.equal(result.model, null);
  assert.ok(result.items.length > 0);
  assert.ok(result.items.length <= 3);
  assert.match(result.warning, /belum dikonfigurasi/);
});

test('generateStudyItems memanggil penyedia AI dan menormalkan jawaban', async () => {
  let captured = null;
  const fetchImpl = async (url, options) => {
    captured = { url, options, body: JSON.parse(options.body) };
    return {
      ok: true,
      status: 200,
      text: async () =>
        JSON.stringify({
          choices: [
            {
              message: {
                content:
                  '```json\n{"items":[{"question":"Apa fungsi kunci primer?",' +
                  '"options":["Menjaga keunikan baris","Mempercepat query",' +
                  '"Menghapus tabel","Menggabungkan tabel"],"correctIndex":0}]}\n```',
              },
            },
          ],
        }),
    };
  };

  const result = await generateStudyItems({
    type: 'quiz',
    text: MATERI,
    count: 3,
    title: 'Basis Data',
    course: 'Basis Data',
    env: {
      NOTEKU_AI_API_KEY: 'test-key',
      NOTEKU_AI_BASE_URL: 'https://ai.example.test/v1/',
      NOTEKU_AI_MODEL: 'model-uji',
    },
    fetchImpl,
  });

  assert.equal(result.source, 'ai');
  assert.equal(result.model, 'model-uji');
  assert.equal(result.warning, null);
  assert.equal(result.items.length, 1);
  const item = result.items[0];
  assert.equal(item.question, 'Apa fungsi kunci primer?');
  assert.equal(item[`option${item.correctAnswer}`], 'Menjaga keunikan baris');
  assert.equal(captured.url, 'https://ai.example.test/v1/chat/completions');
  assert.equal(captured.options.headers.Authorization, 'Bearer test-key');
  assert.equal(captured.body.model, 'model-uji');
  assert.deepEqual(captured.body.response_format, { type: 'json_object' });
  assert.match(captured.body.messages[0].content, /asisten dosen/);
  assert.match(captured.body.messages[1].content, /Basis Data/);
});

test('generateStudyItems mencoba ulang tanpa response_format bila ditolak', async () => {
  const bodies = [];
  let call = 0;
  const fetchImpl = async (_url, options) => {
    call += 1;
    bodies.push(JSON.parse(options.body));
    if (call === 1) {
      return {
        ok: false,
        status: 400,
        text: async () => 'response_format is not supported',
      };
    }
    return {
      ok: true,
      status: 200,
      text: async () =>
        JSON.stringify({
          choices: [
            {
              message: {
                content: JSON.stringify({
                  items: [
                    { question: 'Apa itu indeks?', answer: 'Mempercepat pencarian data.' },
                  ],
                }),
              },
            },
          ],
        }),
    };
  };

  const result = await generateStudyItems({
    type: 'flashcards',
    text: MATERI,
    count: 2,
    env: {
      NOTEKU_AI_API_KEY: 'test-key',
      NOTEKU_AI_BASE_URL: 'https://ai.example.test/v1',
    },
    fetchImpl,
  });

  assert.equal(call, 2);
  assert.ok(bodies[0].response_format);
  assert.equal(bodies[1].response_format, undefined);
  assert.equal(result.source, 'ai');
  assert.deepEqual(result.items, [
    { question: 'Apa itu indeks?', answer: 'Mempercepat pencarian data.' },
  ]);
});

test('generateStudyItems memakai fallback bila AI gagal atau jawabannya rusak', async () => {
  const failingFetch = async () => {
    throw new Error('jaringan putus');
  };
  const failed = await generateStudyItems({
    type: 'flashcards',
    text: MATERI,
    count: 3,
    env: { NOTEKU_AI_API_KEY: 'k', NOTEKU_AI_BASE_URL: 'https://ai.example.test/v1' },
    fetchImpl: failingFetch,
  });
  assert.equal(failed.source, 'fallback');
  assert.match(failed.warning, /tidak dapat dihubungi/i);
  assert.ok(failed.items.length > 0);

  const garbageFetch = async () => ({
    ok: true,
    status: 200,
    text: async () =>
      JSON.stringify({ choices: [{ message: { content: 'bukan json sama sekali' } }] }),
  });
  const garbage = await generateStudyItems({
    type: 'quiz',
    text: MATERI,
    count: 3,
    env: { NOTEKU_AI_API_KEY: 'k', NOTEKU_AI_BASE_URL: 'https://ai.example.test/v1' },
    fetchImpl: garbageFetch,
  });
  assert.equal(garbage.source, 'fallback');
  assert.match(garbage.warning, /tidak dapat dihubungi/i);
});

test('normalizeQuizItems menerima format optionA-D dan correctAnswer huruf', () => {
  const items = normalizeQuizItems([
    {
      question: 'Soal satu?',
      optionA: 'Satu',
      optionB: 'Dua',
      optionC: 'Tiga',
      optionD: 'Empat',
      correctAnswer: 'C',
    },
    {
      question: 'Soal duplikat?',
      optionA: 'Satu',
      optionB: 'Dua',
      optionC: 'Tiga',
      optionD: 'Empat',
      correctAnswer: 'A',
    },
    {
      question: 'Soal duplikat?',
      optionA: 'Satu',
      optionB: 'Dua',
      optionC: 'Tiga',
      optionD: 'Empat',
      correctAnswer: 'A',
    },
    { question: 'Opsi ganda?', options: ['A', 'A', 'B', 'C'], correctIndex: 0 },
  ]);
  assert.equal(items.length, 2);
  assert.equal(items[0][`option${items[0].correctAnswer}`], 'Tiga');
  assert.equal(items[1][`option${items[1].correctAnswer}`], 'Satu');
});

test('normalizeFlashcardItems menerima format Indonesia dan membuang duplikat', () => {
  const cards = normalizeFlashcardItems([
    { pertanyaan: 'Apa itu DBMS?', jawaban: 'Sistem manajemen basis data.' },
    { question: 'Apa itu DBMS?', answer: 'Duplikat.' },
    { question: 'Tanpa jawaban' },
    { front: 'Apa itu indeks?', back: 'Struktur pencarian.' },
  ]);
  assert.deepEqual(cards, [
    { question: 'Apa itu DBMS?', answer: 'Sistem manajemen basis data.' },
    { question: 'Apa itu indeks?', answer: 'Struktur pencarian.' },
  ]);
});

test('parseJsonPayload mengekstrak JSON dari teks berpagar', () => {
  assert.deepEqual(parseJsonPayload('```json\n{"items":[]}\n```'), { items: [] });
  assert.deepEqual(parseJsonPayload('Berikut hasilnya: {"items":[1]} selesai'), {
    items: [1],
  });
  assert.throws(() => parseJsonPayload('tidak ada json'));
});

test('getAiConfig dan getAiStatus membaca variabel lingkungan', () => {
  const groq = getAiConfig({ GROQ_API_KEY: 'gsk_test' });
  assert.equal(groq.configured, true);
  assert.equal(groq.baseUrl, 'https://api.groq.com/openai/v1');
  assert.equal(groq.model, 'llama-3.3-70b-versatile');

  const ollama = getAiConfig({ NOTEKU_AI_BASE_URL: 'http://127.0.0.1:11434/v1' });
  assert.equal(ollama.configured, true);
  assert.equal(ollama.model, 'gpt-4o-mini');

  const custom = getAiConfig({
    NOTEKU_AI_API_KEY: 'k',
    NOTEKU_AI_BASE_URL: 'https://openrouter.ai/api/v1/',
    NOTEKU_AI_MODEL: 'meta-llama/llama-3.1-8b-instruct',
  });
  assert.equal(custom.baseUrl, 'https://openrouter.ai/api/v1');
  assert.equal(custom.model, 'meta-llama/llama-3.1-8b-instruct');

  const status = getAiStatus({});
  assert.equal(status.configured, false);
  assert.equal(status.provider, 'api.openai.com');
});
