'use strict';

/**
 * Layanan pembuatan kuis & flashcard dengan AI untuk NoteKu.
 *
 * Penyedia AI memakai API yang kompatibel dengan OpenAI Chat Completions:
 *   POST {NOTEKU_AI_BASE_URL}/chat/completions
 * sehingga bisa dipakai dengan OpenAI, Groq, OpenRouter, Gemini (endpoint
 * OpenAI-compatible), atau Ollama lokal.
 *
 * Variabel lingkungan:
 *   NOTEKU_AI_API_KEY     API key penyedia (atau OPENAI_API_KEY / GROQ_API_KEY /
 *                         OPENROUTER_API_KEY / GEMINI_API_KEY)
 *   NOTEKU_AI_BASE_URL    default https://api.openai.com/v1 (atau sesuai key)
 *   NOTEKU_AI_MODEL       default gpt-4o-mini (atau model yang cocok)
 *   NOTEKU_AI_TIMEOUT_MS  default 45000
 *
 * Bila AI belum dikonfigurasi atau gagal dihubungi, server memakai generator
 * heuristik lokal (tanpa jaringan) agar fitur tetap berfungsi. Respons selalu
 * menyertakan `source: 'ai' | 'fallback'` dan `warning` bila memakai fallback.
 */

const crypto = require('node:crypto');

class AiError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.statusCode = statusCode;
    this.expose = true;
  }
}

const MIN_TEXT_LENGTH = 200;
const MAX_TEXT_LENGTH = 12000;
const MIN_COUNT = 1;
const MAX_COUNT = 20;
const DEFAULT_COUNT = 5;

const STOPWORDS = new Set([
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
]);

const TOKEN_PATTERN = /[A-Za-z][A-Za-z0-9'’-]*/g;
const BULLET_PATTERN = /^\s*(?:[•▪◦●○■□◆◇\-–—*]+|\d{1,2}[.)])\s*/;

function cleanText(value, maxLength) {
  if (typeof value !== 'string') return '';
  const cleaned = value.replace(/\s+/g, ' ').trim();
  if (!cleaned) return '';
  return cleaned.length > maxLength ? cleaned.slice(0, maxLength).trim() : cleaned;
}

function normalizeText(value) {
  if (typeof value !== 'string') return '';
  return value
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .replace(/\u00A0/g, ' ')
    .replace(/[ \t]+/g, ' ')
    .replace(/ *\n */g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

function shuffle(list) {
  const copy = [...list];
  for (let i = copy.length - 1; i > 0; i -= 1) {
    const j = crypto.randomInt(i + 1);
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

function dedupeBy(items, keyFn) {
  const seen = new Set();
  const result = [];
  for (const item of items) {
    const key = keyFn(item);
    if (!key || seen.has(key)) continue;
    seen.add(key);
    result.push(item);
  }
  return result;
}

// ---------------------------------------------------------------------------
// Konfigurasi penyedia AI
// ---------------------------------------------------------------------------

function getAiConfig(env = process.env) {
  const apiKey = (
    env.NOTEKU_AI_API_KEY ||
    env.OPENAI_API_KEY ||
    env.GROQ_API_KEY ||
    env.OPENROUTER_API_KEY ||
    env.GEMINI_API_KEY ||
    ''
  ).trim();

  let baseUrl = (env.NOTEKU_AI_BASE_URL || env.OPENAI_BASE_URL || '').trim();
  if (!baseUrl) {
    if (env.GROQ_API_KEY && !env.NOTEKU_AI_API_KEY && !env.OPENAI_API_KEY) {
      baseUrl = 'https://api.groq.com/openai/v1';
    } else if (
      env.OPENROUTER_API_KEY &&
      !env.NOTEKU_AI_API_KEY &&
      !env.OPENAI_API_KEY
    ) {
      baseUrl = 'https://openrouter.ai/api/v1';
    } else if (
      env.GEMINI_API_KEY &&
      !env.NOTEKU_AI_API_KEY &&
      !env.OPENAI_API_KEY
    ) {
      baseUrl = 'https://generativelanguage.googleapis.com/v1beta/openai';
    } else {
      baseUrl = 'https://api.openai.com/v1';
    }
  }
  baseUrl = baseUrl.replace(/\/+$/, '');

  let defaultModel = 'gpt-4o-mini';
  if (baseUrl.includes('groq.com')) defaultModel = 'llama-3.3-70b-versatile';
  else if (baseUrl.includes('openrouter.ai')) defaultModel = 'openai/gpt-4o-mini';
  else if (baseUrl.includes('generativelanguage.googleapis.com')) {
    defaultModel = 'gemini-2.0-flash';
  }
  const model = (env.NOTEKU_AI_MODEL || defaultModel).trim();

  const parsedTimeout = Number.parseInt(env.NOTEKU_AI_TIMEOUT_MS || '45000', 10);
  const timeoutMs =
    Number.isFinite(parsedTimeout) && parsedTimeout >= 1000
      ? parsedTimeout
      : 45000;

  const isLocal = /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\])(?::\d+)?/i.test(
    baseUrl,
  );
  return {
    apiKey,
    baseUrl,
    model,
    timeoutMs,
    configured: apiKey.length > 0 || isLocal,
  };
}

function getAiStatus(env = process.env) {
  const config = getAiConfig(env);
  let provider = 'openai';
  try {
    provider = new URL(config.baseUrl).hostname;
  } catch {
    provider = 'unknown';
  }
  return {
    configured: config.configured,
    model: config.model,
    provider,
  };
}

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------

/**
 * Membuat butir kuis/flashcard dari teks materi.
 *
 * @param {object} options
 * @param {'quiz'|'flashcards'} options.type
 * @param {string} options.text
 * @param {number} [options.count]
 * @param {string} [options.title]
 * @param {string} [options.course]
 * @param {object} [options.env]
 * @param {Function} [options.fetchImpl]
 * @returns {Promise<{source: 'ai'|'fallback', model: string|null, items: object[], warning: string|null}>}
 */
async function generateStudyItems({
  type,
  text,
  count = DEFAULT_COUNT,
  title = '',
  course = '',
  env = process.env,
  fetchImpl = globalThis.fetch,
}) {
  if (type !== 'quiz' && type !== 'flashcards') {
    throw new AiError(400, 'Jenis konten harus "quiz" atau "flashcards".');
  }
  const normalized = normalizeText(text);
  const label = type === 'quiz' ? 'kuis' : 'flashcard';
  if (normalized.length < MIN_TEXT_LENGTH) {
    throw new AiError(
      400,
      `Materi terlalu pendek. Gunakan PDF berisi teks minimal ${MIN_TEXT_LENGTH} karakter untuk membuat ${label}.`,
    );
  }

  let requested = Number.parseInt(count, 10);
  if (!Number.isFinite(requested)) requested = DEFAULT_COUNT;
  requested = Math.min(MAX_COUNT, Math.max(MIN_COUNT, requested));

  const config = getAiConfig(env);
  let warning = null;

  if (config.configured) {
    try {
      const items = await callAi({
        config,
        type,
        text: normalized.slice(0, MAX_TEXT_LENGTH),
        count: requested,
        title: cleanText(title, 120),
        course: cleanText(course, 80),
        fetchImpl,
      });
      if (items.length > 0) {
        return { source: 'ai', model: config.model, items, warning: null };
      }
      warning =
        'AI tidak mengembalikan butir yang valid; NoteKu memakai generator lokal.';
    } catch (error) {
      console.error(`[ai] gagal memanggil penyedia AI: ${error.message}`);
      warning = `AI tidak dapat dihubungi (${error.message}); NoteKu memakai generator lokal.`;
    }
  } else {
    warning =
      'Layanan AI belum dikonfigurasi di server; NoteKu memakai generator lokal.';
  }

  const items =
    type === 'quiz'
      ? fallbackQuiz(normalized, requested)
      : fallbackFlashcards(normalized, requested);
  if (items.length === 0) {
    throw new AiError(
      422,
      `Materi terlalu pendek atau kalimatnya tidak cukup jelas untuk dijadikan ${label}.`,
    );
  }
  return {
    source: 'fallback',
    model: null,
    items: items.slice(0, requested),
    warning,
  };
}

// ---------------------------------------------------------------------------
// Pemanggilan penyedia AI (OpenAI-compatible)
// ---------------------------------------------------------------------------

function buildMessages({ type, text, count, title, course }) {
  const context = [
    title ? `Judul materi: ${title}` : null,
    course ? `Mata kuliah: ${course}` : null,
  ]
    .filter(Boolean)
    .join('\n');

  if (type === 'quiz') {
    return [
      {
        role: 'system',
        content:
          'Kamu adalah asisten dosen yang menyusun soal ujian pilihan ganda ' +
          'berbahasa Indonesia dari materi kuliah. Setiap soal harus dapat ' +
          'dijawab hanya berdasarkan materi, memiliki tepat 4 opsi jawaban ' +
          'yang berbeda, dan satu jawaban benar. Sebarkan kunci jawaban ' +
          'secara acak (jangan selalu A). Balas HANYA dengan JSON valid ' +
          'berformat: {"items":[{"question":"...","options":["...","...",' +
          '"...","..."],"correctIndex":0}]} tanpa teks lain.',
      },
      {
        role: 'user',
        content:
          `${context ? `${context}\n\n` : ''}Buat tepat ${count} soal pilihan ` +
          `ganda dari materi berikut:\n\n${text}`,
      },
    ];
  }

  return [
    {
      role: 'system',
      content:
        'Kamu adalah asisten dosen yang membuat flashcard tanya-jawab ' +
        'berbahasa Indonesia dari materi kuliah. Pertanyaan harus singkat ' +
        'dan spesifik; jawaban harus jelas, akurat, dan berdiri sendiri. ' +
        'Balas HANYA dengan JSON valid berformat: ' +
        '{"items":[{"question":"...","answer":"..."}]} tanpa teks lain.',
    },
    {
      role: 'user',
      content:
        `${context ? `${context}\n\n` : ''}Buat tepat ${count} flashcard dari ` +
        `materi berikut:\n\n${text}`,
    },
  ];
}

async function requestCompletion({ config, messages, useJsonFormat, fetchImpl }) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), config.timeoutMs);
  try {
    const body = {
      model: config.model,
      messages,
      temperature: 0.4,
      stream: false,
    };
    if (useJsonFormat) body.response_format = { type: 'json_object' };

    const headers = { 'Content-Type': 'application/json' };
    if (config.apiKey) headers.Authorization = `Bearer ${config.apiKey}`;

    const response = await fetchImpl(`${config.baseUrl}/chat/completions`, {
      method: 'POST',
      headers,
      body: JSON.stringify(body),
      signal: controller.signal,
    });
    const raw = await response.text();
    if (!response.ok) {
      const error = new Error(`HTTP ${response.status}`);
      error.status = response.status;
      error.body = raw.slice(0, 500);
      throw error;
    }
    let parsed;
    try {
      parsed = JSON.parse(raw);
    } catch {
      throw new Error('respons penyedia AI bukan JSON');
    }
    const content = parsed?.choices?.[0]?.message?.content;
    if (typeof content !== 'string' || content.trim().length === 0) {
      throw new Error('penyedia AI mengembalikan jawaban kosong');
    }
    return content;
  } catch (error) {
    if (error && error.name === 'AbortError') {
      throw new Error('waktu tunggu AI habis');
    }
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

async function callAi({ config, type, text, count, title, course, fetchImpl }) {
  if (typeof fetchImpl !== 'function') {
    throw new Error('fetch tidak tersedia di runtime Node ini');
  }
  const messages = buildMessages({ type, text, count, title, course });
  let content;
  try {
    content = await requestCompletion({
      config,
      messages,
      useJsonFormat: true,
      fetchImpl,
    });
  } catch (error) {
    // Sebagian penyedia menolak `response_format`; coba ulang tanpa itu.
    if (error.status === 400 && /response_format|json_object/i.test(error.body || '')) {
      content = await requestCompletion({
        config,
        messages,
        useJsonFormat: false,
        fetchImpl,
      });
    } else {
      throw error;
    }
  }

  const parsed = parseJsonPayload(content);
  const rawItems = extractRawItems(parsed);
  const items =
    type === 'quiz'
      ? normalizeQuizItems(rawItems)
      : normalizeFlashcardItems(rawItems);
  return items.slice(0, count);
}

function parseJsonPayload(content) {
  const trimmed = content.trim();
  const withoutFence = trimmed
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/\s*```$/i, '')
    .trim();
  try {
    return JSON.parse(withoutFence);
  } catch {
    // Cari objek/array JSON pertama di dalam teks.
    const start = withoutFence.search(/[[{]/);
    if (start < 0) throw new Error('jawaban AI tidak berisi JSON');
    const open = withoutFence[start];
    const close = open === '{' ? '}' : ']';
    const end = withoutFence.lastIndexOf(close);
    if (end <= start) throw new Error('jawaban AI tidak berisi JSON yang lengkap');
    try {
      return JSON.parse(withoutFence.slice(start, end + 1));
    } catch {
      throw new Error('JSON dari AI tidak valid');
    }
  }
}

function extractRawItems(parsed) {
  if (Array.isArray(parsed)) return parsed;
  if (parsed && typeof parsed === 'object') {
    for (const key of ['items', 'questions', 'flashcards', 'data', 'soal', 'kartu']) {
      if (Array.isArray(parsed[key])) return parsed[key];
    }
  }
  return [];
}

function normalizeQuizItems(rawItems) {
  const result = [];
  for (const raw of rawItems) {
    if (!raw || typeof raw !== 'object') continue;
    const question = cleanText(
      raw.question ?? raw.pertanyaan ?? raw.q ?? raw.soal,
      500,
    );
    let options = null;
    if (Array.isArray(raw.options)) options = raw.options;
    else if (Array.isArray(raw.opsi)) options = raw.opsi;
    else if (Array.isArray(raw.answers)) options = raw.answers;
    if (!options) {
      options = [
        raw.optionA ?? raw.a,
        raw.optionB ?? raw.b,
        raw.optionC ?? raw.c,
        raw.optionD ?? raw.d,
      ];
    }
    options = options.map((option) => cleanText(option, 200));
    if (!question || options.length !== 4 || options.some((o) => !o)) continue;
    if (new Set(options.map((o) => o.toLowerCase())).size !== 4) continue;

    let correctIndex = -1;
    if (
      Number.isInteger(raw.correctIndex) &&
      raw.correctIndex >= 0 &&
      raw.correctIndex < 4
    ) {
      correctIndex = raw.correctIndex;
    } else {
      const answerRaw = raw.correctAnswer ?? raw.answer ?? raw.jawaban;
      if (typeof answerRaw === 'number' && answerRaw >= 0 && answerRaw < 4) {
        correctIndex = answerRaw;
      } else if (typeof answerRaw === 'string') {
        const value = answerRaw.trim();
        const letter = value.toUpperCase();
        if (['A', 'B', 'C', 'D'].includes(letter)) {
          correctIndex = letter.charCodeAt(0) - 65;
        } else {
          correctIndex = options.findIndex(
            (option) => option.toLowerCase() === value.toLowerCase(),
          );
        }
      }
    }
    if (correctIndex < 0 || correctIndex > 3) continue;

    const correctText = options[correctIndex];
    const shuffled = shuffle(options);
    const newIndex = shuffled.indexOf(correctText);
    result.push({
      question,
      optionA: shuffled[0],
      optionB: shuffled[1],
      optionC: shuffled[2],
      optionD: shuffled[3],
      correctAnswer: 'ABCD'[newIndex],
    });
  }
  return dedupeBy(result, (item) => item.question.toLowerCase());
}

function normalizeFlashcardItems(rawItems) {
  const result = [];
  for (const raw of rawItems) {
    if (!raw || typeof raw !== 'object') continue;
    const question = cleanText(
      raw.question ?? raw.pertanyaan ?? raw.front ?? raw.q,
      300,
    );
    const answer = cleanText(
      raw.answer ?? raw.jawaban ?? raw.back ?? raw.a,
      500,
    );
    if (!question || !answer) continue;
    result.push({ question, answer });
  }
  return dedupeBy(result, (item) => item.question.toLowerCase());
}

// ---------------------------------------------------------------------------
// Generator heuristik lokal (fallback tanpa AI)
// ---------------------------------------------------------------------------

function extractSentences(
  text,
  { minLength = 45, maxLength = 300, minWords = 7 } = {},
) {
  const lines = [];
  for (const rawLine of text.split('\n')) {
    let line = rawLine.trim();
    if (!line) continue;
    if (
      line.length <= 60 &&
      line === line.toUpperCase() &&
      /[A-Z]/.test(line)
    ) {
      continue;
    }
    line = line.replace(BULLET_PATTERN, '').trim();
    if (line) lines.push(line);
  }
  const parts = lines.join('\n').split(/(?<=[.!?])\s+|\n+/);
  const result = [];
  for (const part of parts) {
    let sentence = part.replace(/\s+/g, ' ').trim();
    sentence = sentence.replace(BULLET_PATTERN, '').trim();
    if (sentence.length < minLength || sentence.length > maxLength) continue;
    const words = (sentence.match(TOKEN_PATTERN) || []).length;
    if (words < minWords) continue;
    const letters = (sentence.match(/[A-Za-z]/g) || []).length;
    if (letters < sentence.length * 0.55) continue;
    if (sentence.toLowerCase().startsWith('daftar pustaka')) continue;
    result.push(sentence);
  }
  return result;
}

function tokenize(text) {
  return text.match(TOKEN_PATTERN) || [];
}

function isCapitalized(word) {
  if (!word) return false;
  const first = word[0];
  return first === first.toUpperCase() && first !== first.toLowerCase();
}

function isGoodTerm(word) {
  if (word.length < 4 || word.length > 24) return false;
  if (STOPWORDS.has(word)) return false;
  if (/^\d+$/.test(word)) return false;
  if (!/[aeiouAEIOU]/.test(word)) return false;
  return true;
}

function displayTerm(word) {
  const trimmed = word.replace(/^[^A-Za-z0-9]+|[^A-Za-z0-9]+$/g, '');
  if (!trimmed) return word;
  const hasInnerUpper =
    trimmed.length > 1 && /[A-Z]/.test(trimmed.slice(1));
  if (hasInnerUpper || /\d/.test(trimmed)) return trimmed;
  return trimmed.toLowerCase();
}

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function fallbackQuiz(text, count) {
  const sentences = extractSentences(text);
  if (sentences.length === 0) return [];

  const docFreq = new Map();
  for (const sentence of sentences) {
    const unique = new Set(tokenize(sentence).map((t) => t.toLowerCase()));
    for (const token of unique) {
      docFreq.set(token, (docFreq.get(token) || 0) + 1);
    }
  }

  const termPool = new Map();
  const candidatesPerSentence = [];
  for (const sentence of sentences) {
    const matches = sentence.match(TOKEN_PATTERN) || [];
    const candidates = [];
    const seen = new Set();
    for (let i = 0; i < matches.length; i += 1) {
      const word = matches[i];
      const lower = word.toLowerCase();
      if (seen.has(lower)) continue;
      seen.add(lower);
      const term = lower.replace(/[’']s$/, '');
      if (!isGoodTerm(term)) continue;
      const frequency = docFreq.get(lower) || 1;
      if (sentences.length >= 6 && frequency > sentences.length * 0.5) continue;
      if (!termPool.has(lower)) termPool.set(lower, word);
      let score = Math.min(14, Math.max(4, term.length)) * 2;
      if (term.length > 18) score -= 8;
      if (/[0-9]/.test(word)) score += 3;
      if (i > 0 && isCapitalized(word)) score += 2;
      if (frequency >= 2 && frequency <= 8) score += 2;
      if (i === 0) score -= 2;
      candidates.push({ word, score, index: i });
    }
    candidates.sort((a, b) => {
      if (b.score !== a.score) return b.score - a.score;
      return a.word.toLowerCase().localeCompare(b.word.toLowerCase());
    });
    candidatesPerSentence.push(candidates);
  }

  const pool = [...termPool.values()].sort();
  if (pool.length < 4) return [];

  const order = shuffle(sentences.map((_, index) => index));
  const usedPerSentence = sentences.map(() => 0);
  const questions = [];

  for (let pass = 0; pass < 3 && questions.length < count; pass += 1) {
    for (const index of order) {
      if (questions.length >= count) break;
      const sentence = sentences[index];
      const candidates = candidatesPerSentence[index];
      while (
        usedPerSentence[index] < candidates.length &&
        usedPerSentence[index] <= pass
      ) {
        const candidate = candidates[usedPerSentence[index]];
        usedPerSentence[index] += 1;
        const question = buildClozeQuestion({
          sentence,
          candidate,
          pool,
          sentenceTokens: new Set(
            tokenize(sentence).map((token) => token.toLowerCase()),
          ),
        });
        if (question) {
          questions.push(question);
          break;
        }
      }
    }
  }
  return dedupeBy(questions, (item) => item.question.toLowerCase());
}

function buildClozeQuestion({ sentence, candidate, pool, sentenceTokens }) {
  const word = candidate.word;
  const lower = word.toLowerCase();
  const answer = displayTerm(word);

  const distractors = [];
  const answerLower = answer.toLowerCase();
  for (const term of pool) {
    const termLower = term.toLowerCase();
    if (termLower === lower || sentenceTokens.has(termLower)) continue;
    if (
      termLower === answerLower ||
      termLower.includes(answerLower) ||
      answerLower.includes(termLower)
    ) {
      continue;
    }
    const display = displayTerm(term);
    if (distractors.some((d) => d.toLowerCase() === display.toLowerCase())) {
      continue;
    }
    distractors.push(display);
  }
  if (distractors.length < 3) return null;

  distractors.sort((a, b) => {
    const byLength =
      Math.abs(a.length - answer.length) - Math.abs(b.length - answer.length);
    if (byLength !== 0) return byLength;
    return a.toLowerCase().localeCompare(b.toLowerCase());
  });

  const picked = [];
  for (const distractor of distractors) {
    if (picked.length === 3) break;
    const first = distractor[0].toLowerCase();
    if (!picked.some((p) => p[0].toLowerCase() === first)) picked.push(distractor);
  }
  for (const distractor of distractors) {
    if (picked.length === 3) break;
    if (!picked.includes(distractor)) picked.push(distractor);
  }
  if (picked.length < 3) return null;

  const blankPattern = new RegExp(
    `(?<![A-Za-z0-9])${escapeRegExp(word)}(?![A-Za-z0-9])`,
    'i',
  );
  const cloze = sentence.replace(blankPattern, '____').trim();
  if (!cloze.includes('____') || cloze === sentence) return null;

  const options = shuffle([answer, ...picked]);
  const correctIndex = options.indexOf(answer);
  return {
    question: `Lengkapi pernyataan berikut:\n"${cloze}"`,
    optionA: options[0],
    optionB: options[1],
    optionC: options[2],
    optionD: options[3],
    correctAnswer: 'ABCD'[correctIndex],
  };
}

const DEFINITION_PATTERN =
  /^(.{3,70}?)\s+(adalah|merupakan|ialah|yaitu|merujuk pada|didefinisikan sebagai|berarti)\s+(.{10,300})$/i;

function fallbackFlashcards(text, count) {
  const sentences = extractSentences(text, {
    minLength: 30,
    maxLength: 300,
    minWords: 5,
  });
  const cards = [];
  for (const sentence of sentences) {
    const definition = DEFINITION_PATTERN.exec(sentence);
    if (definition) {
      const term = definition[1]
        .replace(BULLET_PATTERN, '')
        .replace(/^["“”'‘’]+|["“”'‘’]+$/g, '')
        .trim();
      const predicate = definition[3].trim();
      if (term.length >= 3 && predicate.length >= 10) {
        cards.push({
          question: `Apa yang dimaksud dengan ${term}?`,
          answer: predicate,
        });
        continue;
      }
    }

    const tokens = tokenize(sentence);
    let best = null;
    for (const token of tokens) {
      const lower = token.toLowerCase();
      if (!isGoodTerm(lower)) continue;
      if (!best || token.length > best.length) best = token;
    }
    if (!best) continue;
    const blanked = sentence.replace(
      new RegExp(`(?<![A-Za-z0-9])${escapeRegExp(best)}(?![A-Za-z0-9])`, 'i'),
      '____',
    );
    if (!blanked.includes('____')) continue;
    cards.push({
      question: `Lengkapi pernyataan berikut: "${blanked}"`,
      answer: displayTerm(best),
    });
  }
  return dedupeBy(cards, (card) => card.question.toLowerCase()).slice(0, count);
}

module.exports = {
  AiError,
  MAX_COUNT,
  MAX_TEXT_LENGTH,
  MIN_TEXT_LENGTH,
  fallbackFlashcards,
  fallbackQuiz,
  generateStudyItems,
  getAiConfig,
  getAiStatus,
  normalizeFlashcardItems,
  normalizeQuizItems,
  normalizeText,
  parseJsonPayload,
};
