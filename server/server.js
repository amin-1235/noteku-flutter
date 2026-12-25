'use strict';

/**
 * Server API NoteKu (tanpa dependensi npm; bcryptjs di-vendor di ./vendor).
 *
 * Endpoint:
 *   GET  /v1/health          -> status server, versi, dan status AI
 *   GET  /v1/config          -> konfigurasi aplikasi dari api/data/config.json
 *   POST /v1/auth/login      -> { email, password } => { token, user }
 *   POST /v1/auth/register   -> { nama, email, password } => { token, user }
 *   GET  /v1/auth/me         -> validasi token Bearer => { user }
 *   PUT  /v1/auth/profile    -> perbarui nama/email akun (Bearer) => { user }
 *   POST /v1/auth/logout     -> { ok: true } (token JWT bersifat stateless)
 *   POST /v1/ai/generate     -> buat kuis/flashcard dengan AI (fallback lokal)
 *   GET  /v1/version         -> manifest rilis dari version.json
 *   GET  /apk/<file>.apk     -> mengirim APK dari folder ./apk
 *
 * Data pengguna dan config dapat diubah langsung di:
 *   /var/www/noteku/api/data/users.json
 *   /var/www/noteku/api/data/config.json
 * (default lokal: ./api/data, atau set NOTEKU_DATA_DIR).
 *
 * Jalankan di belakang reverse proxy TLS (Nginx/Caddy) untuk produksi dan
 * set JWT_SECRET ke string acak yang panjang. Untuk mengaktifkan AI, set
 * NOTEKU_AI_API_KEY (lihat server/lib/ai.js).
 */

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const bcrypt = require('./vendor/bcrypt.js');
const {
  AttemptLimiter,
  clientIp,
  extractBearer,
  signJwt,
  verifyJwt,
} = require('./lib/security.js');
const {
  AiError,
  generateStudyItems,
  getAiStatus,
} = require('./lib/ai.js');
const { loadEnvFile } = require('./lib/env.js');

// Muat server/.env bila ada; variabel environment yang sudah diset menang.
loadEnvFile(path.join(__dirname, '.env'));

const PORT = Number.parseInt(process.env.PORT || '3000', 10);
const HOST = process.env.HOST || '0.0.0.0';
const ROOT = __dirname;

const DATA_DIR = process.env.NOTEKU_DATA_DIR || path.join(ROOT, 'api', 'data');
const CONFIG_FILE = path.join(DATA_DIR, 'config.json');
const USERS_FILE = path.join(DATA_DIR, 'users.json');
const VERSION_FILE = path.join(ROOT, 'version.json');
const APK_DIR = path.join(ROOT, 'apk');

const DEFAULT_JWT_SECRET = 'noteku-dev-secret-ganti-di-produksi';
const JWT_SECRET = process.env.JWT_SECRET || DEFAULT_JWT_SECRET;
const parsedTtl = Number.parseInt(process.env.JWT_TTL_SECONDS || '2592000', 10);
const JWT_TTL_SECONDS = Number.isFinite(parsedTtl) && parsedTtl > 0
  ? parsedTtl
  : 30 * 24 * 60 * 60;

const MAX_BODY_BYTES = 64 * 1024;
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

let APP_VERSION = '1.2.0';
try {
  const manifest = JSON.parse(fs.readFileSync(VERSION_FILE, 'utf8'));
  if (manifest && typeof manifest.versionName === 'string') {
    APP_VERSION = manifest.versionName;
  }
} catch {
  // version.json opsional untuk health check.
}

const loginLimiter = new AttemptLimiter({ windowMs: 15 * 60 * 1000, max: 10 });
const registerLimiter = new AttemptLimiter({ windowMs: 60 * 60 * 1000, max: 20 });
const aiLimiter = new AttemptLimiter({ windowMs: 10 * 60 * 1000, max: 30 });

class HttpError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.statusCode = statusCode;
    this.expose = true;
  }
}

function applyCommonHeaders(res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, HEAD, OPTIONS');
}

function sendJson(res, statusCode, payload) {
  const body = Buffer.from(JSON.stringify(payload), 'utf8');
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': body.length,
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    let tooLarge = false;
    const chunks = [];
    req.on('data', (chunk) => {
      if (tooLarge) return;
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        tooLarge = true;
        reject(new HttpError(413, 'Permintaan terlalu besar.'));
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (tooLarge) return;
      if (size === 0) {
        resolve(null);
        return;
      }
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(new HttpError(400, 'Format JSON tidak valid.'));
      }
    });
    req.on('error', () => {
      if (!tooLarge) reject(new HttpError(400, 'Permintaan tidak dapat dibaca.'));
    });
  });
}

function normalizeEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

function publicUser(user) {
  return {
    id: user.id,
    nama: user.nama,
    email: user.email,
  };
}

let usersLock = Promise.resolve();

/** Serializes register/profile requests so concurrent writes cannot overwrite. */
function withUsersLock(task) {
  const next = usersLock.then(task, task);
  usersLock = next.then(
    () => undefined,
    () => undefined,
  );
  return next;
}

async function loadUsers() {
  let raw;
  try {
    raw = await fs.promises.readFile(USERS_FILE, 'utf8');
  } catch (error) {
    if (error.code === 'ENOENT') return [];
    throw error;
  }
  const parsed = JSON.parse(raw);
  if (Array.isArray(parsed)) return parsed;
  if (parsed && Array.isArray(parsed.users)) return parsed.users;
  throw new Error('users.json harus berisi array "users"');
}

async function saveUsers(users) {
  await fs.promises.mkdir(DATA_DIR, { recursive: true });
  const tmpFile = `${USERS_FILE}.${process.pid}.tmp`;
  const payload = `${JSON.stringify({ users }, null, 2)}\n`;
  await fs.promises.writeFile(tmpFile, payload, { encoding: 'utf8', mode: 0o600 });
  await fs.promises.rename(tmpFile, USERS_FILE);
}

function signToken(user) {
  return signJwt(
    { sub: user.id, email: user.email, nama: user.nama },
    JWT_SECRET,
    JWT_TTL_SECONDS,
  );
}

function verifyPassword(password, hash) {
  if (typeof hash !== 'string' || hash.length === 0) return false;
  try {
    return bcrypt.compareSync(password, hash);
  } catch {
    return false;
  }
}

/** Mengembalikan user dari token Bearer yang valid dan masih terdaftar. */
async function authenticate(req) {
  const token = extractBearer(req);
  if (!token) return null;
  const payload = verifyJwt(token, JWT_SECRET);
  if (!payload || typeof payload.sub !== 'string') return null;
  const users = await loadUsers();
  const user = users.find((item) => item && item.id === payload.sub);
  return user || null;
}

function requireAuthMessage() {
  return new HttpError(401, 'Sesi berakhir. Silakan masuk kembali.');
}

async function handleHealth(req, res) {
  sendJson(res, 200, {
    status: 'ok',
    service: 'noteku-api',
    version: APP_VERSION,
    time: new Date().toISOString(),
    ai: getAiStatus(),
  });
}

async function handleConfig(req, res) {
  let raw;
  try {
    raw = await fs.promises.readFile(CONFIG_FILE, 'utf8');
  } catch (error) {
    console.error('[config] gagal membaca config.json:', error.message);
    throw new HttpError(500, 'Konfigurasi server belum tersedia.');
  }
  let config;
  try {
    config = JSON.parse(raw);
  } catch (error) {
    console.error('[config] config.json tidak valid:', error.message);
    throw new HttpError(500, 'Konfigurasi server tidak valid.');
  }
  if (!config || typeof config !== 'object' || Array.isArray(config)) {
    throw new HttpError(500, 'Konfigurasi server tidak valid.');
  }
  sendJson(res, 200, config);
}

async function handleLogin(req, res) {
  const body = await readJsonBody(req);
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new HttpError(400, 'Email dan password wajib diisi.');
  }
  const email = normalizeEmail(body.email);
  const password = typeof body.password === 'string' ? body.password : '';
  if (!email) throw new HttpError(400, 'Email wajib diisi.');
  if (!EMAIL_PATTERN.test(email)) throw new HttpError(400, 'Format email tidak valid.');
  if (!password) throw new HttpError(400, 'Password wajib diisi.');

  const limitKey = `${clientIp(req)}|${email}`;
  const limit = loginLimiter.check(limitKey);
  if (limit.blocked) {
    res.setHeader('Retry-After', String(limit.retryAfterSeconds));
    const minutes = Math.max(1, Math.ceil(limit.retryAfterSeconds / 60));
    throw new HttpError(
      429,
      `Terlalu banyak percobaan masuk. Coba lagi dalam ${minutes} menit.`,
    );
  }

  const users = await loadUsers();
  const user = users.find((item) => normalizeEmail(item.email) === email);
  if (!user || !verifyPassword(password, user.passwordHash)) {
    loginLimiter.fail(limitKey);
    throw new HttpError(401, 'Email atau password salah.');
  }
  loginLimiter.reset(limitKey);
  sendJson(res, 200, {
    token: signToken(user),
    user: publicUser(user),
  });
}

async function handleRegister(req, res) {
  const body = await readJsonBody(req);
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new HttpError(400, 'Data pendaftaran wajib diisi.');
  }
  const nama = typeof body.nama === 'string' ? body.nama.trim() : '';
  const email = normalizeEmail(body.email);
  const password = typeof body.password === 'string' ? body.password : '';

  if (!nama) throw new HttpError(400, 'Nama wajib diisi.');
  if (nama.length > 80) throw new HttpError(400, 'Nama maksimal 80 karakter.');
  if (!EMAIL_PATTERN.test(email)) throw new HttpError(400, 'Format email tidak valid.');
  if (email.length > 254) throw new HttpError(400, 'Email terlalu panjang.');
  if (password.length < 6) {
    throw new HttpError(400, 'Password minimal 6 karakter.');
  }
  if (password.length > 128) {
    throw new HttpError(400, 'Password maksimal 128 karakter.');
  }

  const ip = clientIp(req);
  const limit = registerLimiter.check(ip);
  if (limit.blocked) {
    res.setHeader('Retry-After', String(limit.retryAfterSeconds));
    throw new HttpError(
      429,
      'Terlalu banyak pendaftaran dari perangkat ini. Coba lagi nanti.',
    );
  }

  let result;
  try {
    result = await withUsersLock(async () => {
      const users = await loadUsers();
      if (users.some((item) => normalizeEmail(item.email) === email)) {
        throw new HttpError(409, 'Email sudah terdaftar. Silakan masuk.');
      }
      const user = {
        id: `u_${crypto.randomBytes(8).toString('hex')}`,
        nama,
        email,
        passwordHash: bcrypt.hashSync(password, 10),
        createdAt: new Date().toISOString(),
      };
      users.push(user);
      await saveUsers(users);
      return user;
    });
  } catch (error) {
    if (error instanceof HttpError && error.statusCode === 409) {
      registerLimiter.fail(ip);
    }
    throw error;
  }

  sendJson(res, 200, {
    token: signToken(result),
    user: publicUser(result),
  });
}

async function handleMe(req, res) {
  const user = await authenticate(req);
  if (!user) throw requireAuthMessage();
  sendJson(res, 200, { user: publicUser(user) });
}

async function handleLogout(req, res) {
  // JWT bersifat stateless; klien menghapus token dari penyimpanan aman.
  sendJson(res, 200, { ok: true, message: 'Berhasil keluar.' });
}

async function handleProfile(req, res) {
  const current = await authenticate(req);
  if (!current) throw requireAuthMessage();

  const body = await readJsonBody(req);
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new HttpError(400, 'Data profil wajib diisi.');
  }
  const nama = typeof body.nama === 'string' ? body.nama.trim() : '';
  const email = normalizeEmail(body.email);
  if (!nama) throw new HttpError(400, 'Nama wajib diisi.');
  if (nama.length > 80) throw new HttpError(400, 'Nama maksimal 80 karakter.');
  if (!EMAIL_PATTERN.test(email)) throw new HttpError(400, 'Format email tidak valid.');
  if (email.length > 254) throw new HttpError(400, 'Email terlalu panjang.');

  const updated = await withUsersLock(async () => {
    const users = await loadUsers();
    const index = users.findIndex((item) => item && item.id === current.id);
    if (index < 0) throw requireAuthMessage();
    const duplicate = users.some(
      (item, i) => i !== index && normalizeEmail(item.email) === email,
    );
    if (duplicate) {
      throw new HttpError(409, 'Email sudah digunakan akun lain.');
    }
    users[index] = { ...users[index], nama, email };
    await saveUsers(users);
    return users[index];
  });

  sendJson(res, 200, { user: publicUser(updated) });
}

async function handleAi(req, res) {
  // Token opsional: bila dikirim harus valid; tamu online tetap boleh memakai AI.
  if (req.headers.authorization) {
    const user = await authenticate(req);
    if (!user) throw requireAuthMessage();
  }

  const ip = clientIp(req);
  const limit = aiLimiter.check(ip);
  if (limit.blocked) {
    res.setHeader('Retry-After', String(limit.retryAfterSeconds));
    throw new HttpError(
      429,
      'Terlalu banyak permintaan AI. Coba lagi beberapa saat lagi.',
    );
  }
  aiLimiter.fail(ip);

  const body = await readJsonBody(req);
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new HttpError(400, 'Permintaan AI tidak valid.');
  }
  const result = await generateStudyItems({
    type: body.type,
    text: body.text,
    count: body.count,
    title: body.title,
    course: body.course,
  });
  sendJson(res, 200, result);
}

function handleVersion(req, res) {
  fs.readFile(VERSION_FILE, 'utf8', (err, raw) => {
    if (err) {
      console.error('[version] gagal membaca version.json:', err.message);
      sendJson(res, 500, { error: 'version_manifest_unavailable' });
      return;
    }
    try {
      const manifest = JSON.parse(raw);
      const body = Buffer.from(JSON.stringify(manifest), 'utf8');
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Content-Length': body.length,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
      });
      res.end(req.method === 'HEAD' ? undefined : body);
    } catch (parseError) {
      console.error('[version] version.json tidak valid:', parseError.message);
      sendJson(res, 500, { error: 'invalid_version_manifest' });
    }
  });
}

function handleApk(req, res, rawName) {
  let fileName;
  try {
    fileName = decodeURIComponent(rawName);
  } catch {
    sendJson(res, 400, { error: 'invalid_file_name' });
    return;
  }

  // Tolak path traversal dan hanya izinkan berkas .apk langsung di folder apk.
  if (
    !fileName.toLowerCase().endsWith('.apk') ||
    fileName.includes('/') ||
    fileName.includes('\\') ||
    fileName.includes('\0') ||
    path.basename(fileName) !== fileName
  ) {
    sendJson(res, 400, { error: 'invalid_file_name' });
    return;
  }

  const filePath = path.join(APK_DIR, fileName);
  const relative = path.relative(APK_DIR, filePath);
  if (relative.startsWith('..') || path.isAbsolute(relative)) {
    sendJson(res, 400, { error: 'invalid_file_path' });
    return;
  }

  fs.stat(filePath, (err, stat) => {
    if (err || !stat.isFile()) {
      sendJson(res, 404, { error: 'apk_not_found' });
      return;
    }
    res.writeHead(200, {
      'Content-Type': 'application/vnd.android.package-archive',
      'Content-Length': stat.size,
      'Content-Disposition': `attachment; filename="${fileName}"`,
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
    });
    if (req.method === 'HEAD') {
      res.end();
      return;
    }
    const stream = fs.createReadStream(filePath);
    stream.on('error', (streamError) => {
      console.error('[apk] gagal mengirim berkas:', streamError.message);
      res.destroy();
    });
    stream.pipe(res);
  });
}

function methodNotAllowed(res, allowed) {
  res.setHeader('Allow', allowed);
  sendJson(res, 405, { message: 'Metode tidak diizinkan.' });
}

async function handleRequest(req, res) {
  if (!req.url) {
    sendJson(res, 400, { message: 'Permintaan tidak valid.' });
    return;
  }

  let pathname;
  try {
    pathname = new URL(req.url, 'http://localhost').pathname;
  } catch {
    sendJson(res, 400, { message: 'Permintaan tidak valid.' });
    return;
  }

  applyCommonHeaders(res);

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  const isGet = req.method === 'GET' || req.method === 'HEAD';

  if (pathname === '/v1/health' || pathname === '/v1/health/' || pathname === '/health') {
    if (!isGet) return methodNotAllowed(res, 'GET, HEAD');
    await handleHealth(req, res);
    return;
  }

  if (pathname === '/v1/config' || pathname === '/v1/config/') {
    if (!isGet) return methodNotAllowed(res, 'GET, HEAD');
    await handleConfig(req, res);
    return;
  }

  if (pathname === '/v1/auth/login' || pathname === '/v1/auth/login/') {
    if (req.method !== 'POST') return methodNotAllowed(res, 'POST');
    await handleLogin(req, res);
    return;
  }

  if (pathname === '/v1/auth/register' || pathname === '/v1/auth/register/') {
    if (req.method !== 'POST') return methodNotAllowed(res, 'POST');
    await handleRegister(req, res);
    return;
  }

  if (pathname === '/v1/auth/me' || pathname === '/v1/auth/me/') {
    if (!isGet) return methodNotAllowed(res, 'GET, HEAD');
    await handleMe(req, res);
    return;
  }

  if (pathname === '/v1/auth/profile' || pathname === '/v1/auth/profile/') {
    if (req.method !== 'PUT' && req.method !== 'POST') {
      return methodNotAllowed(res, 'PUT, POST');
    }
    await handleProfile(req, res);
    return;
  }

  if (pathname === '/v1/auth/logout' || pathname === '/v1/auth/logout/') {
    if (req.method !== 'POST') return methodNotAllowed(res, 'POST');
    await handleLogout(req, res);
    return;
  }

  if (pathname === '/v1/ai/generate' || pathname === '/v1/ai/generate/') {
    if (req.method !== 'POST') return methodNotAllowed(res, 'POST');
    await handleAi(req, res);
    return;
  }

  if (pathname === '/v1/version' || pathname === '/v1/version/') {
    if (!isGet) return methodNotAllowed(res, 'GET, HEAD');
    handleVersion(req, res);
    return;
  }

  if (pathname.startsWith('/apk/')) {
    if (!isGet) return methodNotAllowed(res, 'GET, HEAD');
    handleApk(req, res, pathname.slice('/apk/'.length));
    return;
  }

  sendJson(res, 404, { message: 'Endpoint tidak ditemukan.' });
}

const server = http.createServer((req, res) => {
  handleRequest(req, res).catch((error) => {
    if (res.headersSent) {
      res.destroy();
      return;
    }
    if (error instanceof HttpError || error instanceof AiError) {
      sendJson(res, error.statusCode, { message: error.message });
      return;
    }
    console.error(`[server] ${req.method} ${req.url} gagal:`, error);
    sendJson(res, 500, { message: 'Terjadi kesalahan pada server.' });
  });
});

server.on('error', (error) => {
  if (error && error.code === 'EADDRINUSE') {
    console.error(`Port ${PORT} sudah digunakan. Hentikan proses lain atau atur PORT.`);
  } else {
    console.error('Server gagal berjalan:', error);
  }
  process.exit(1);
});

server.listen(PORT, HOST, () => {
  if (JWT_SECRET === DEFAULT_JWT_SECRET) {
    console.warn(
      'PERINGATAN: JWT_SECRET belum diatur. Gunakan JWT_SECRET acak di produksi.',
    );
  }
  const ai = getAiStatus();
  console.log(`NoteKu API server berjalan di http://${HOST}:${PORT}`);
  console.log(`  GET  /v1/config         -> ${CONFIG_FILE}`);
  console.log(`  POST /v1/auth/login     (pengguna: ${USERS_FILE})`);
  console.log(`  POST /v1/auth/register`);
  console.log(`  GET  /v1/auth/me        (validasi token)`);
  console.log(`  PUT  /v1/auth/profile   (ubah nama/email)`);
  console.log(`  POST /v1/ai/generate    (AI: ${ai.configured ? `aktif, model ${ai.model}` : 'belum dikonfigurasi, memakai fallback lokal'})`);
  console.log(`  GET  /v1/health`);
  console.log(`  GET  /v1/version        -> ${VERSION_FILE}`);
  console.log(`  GET  /apk/<file>        -> ${APK_DIR}`);
  console.log('Produksi: pasang reverse proxy HTTPS dan set JWT_SECRET.');
});
