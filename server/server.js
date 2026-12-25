'use strict';

/**
 * Server API NoteKu (tanpa dependensi npm; bcryptjs di-vendor di ./vendor).
 *
 * Endpoint:
 *   GET  /v1/health          -> { status: 'ok' } (alias: /health)
 *   GET  /v1/config          -> konfigurasi aplikasi dari api/data/config.json
 *   POST /v1/auth/login      -> { email, password } => { token, user }
 *   POST /v1/auth/register   -> { nama, email, password } => { token, user }
 *   GET  /v1/version         -> manifest rilis dari version.json (updater lama)
 *   GET  /apk/<file>.apk     -> mengirim APK dari folder ./apk
 *
 * Data pengguna dan config dapat diubah langsung di:
 *   /var/www/noteku/api/data/users.json
 *   /var/www/noteku/api/data/config.json
 * (default lokal: ./api/data, atau set NOTEKU_DATA_DIR).
 *
 * Jalankan di belakang reverse proxy TLS (Nginx/Caddy) untuk produksi dan
 * set JWT_SECRET ke string acak yang panjang.
 */

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const bcrypt = require('./vendor/bcrypt.js');

const PORT = Number.parseInt(process.env.PORT || '3000', 10);
const HOST = process.env.HOST || '0.0.0.0';
const ROOT = __dirname;

const DATA_DIR = process.env.NOTEKU_DATA_DIR || path.join(ROOT, 'api', 'data');
const CONFIG_FILE = path.join(DATA_DIR, 'config.json');
const USERS_FILE = path.join(DATA_DIR, 'users.json');
const VERSION_FILE = path.join(ROOT, 'version.json');
const APK_DIR = path.join(ROOT, 'apk');

const JWT_SECRET = process.env.JWT_SECRET || 'noteku-dev-secret-ganti-di-produksi';
const parsedTtl = Number.parseInt(process.env.JWT_TTL_SECONDS || '2592000', 10);
const JWT_TTL_SECONDS = Number.isFinite(parsedTtl) && parsedTtl > 0
  ? parsedTtl
  : 30 * 24 * 60 * 60;

const MAX_BODY_BYTES = 64 * 1024;
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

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
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, HEAD, OPTIONS');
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

/** Serializes register requests so two concurrent signups cannot overwrite. */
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
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: 'HS256', typ: 'JWT' };
  const payload = {
    sub: user.id,
    email: user.email,
    nama: user.nama,
    iat: now,
    exp: now + JWT_TTL_SECONDS,
  };
  const encodedHeader = Buffer.from(JSON.stringify(header), 'utf8')
    .toString('base64url');
  const encodedPayload = Buffer.from(JSON.stringify(payload), 'utf8')
    .toString('base64url');
  const signature = crypto
    .createHmac('sha256', JWT_SECRET)
    .update(`${encodedHeader}.${encodedPayload}`)
    .digest('base64url');
  return `${encodedHeader}.${encodedPayload}.${signature}`;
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
  if (!password) throw new HttpError(400, 'Password wajib diisi.');

  const users = await loadUsers();
  const user = users.find((item) => normalizeEmail(item.email) === email);
  if (!user || typeof user.passwordHash !== 'string') {
    throw new HttpError(401, 'Email atau password salah.');
  }
  const valid = bcrypt.compareSync(password, user.passwordHash);
  if (!valid) {
    throw new HttpError(401, 'Email atau password salah.');
  }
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
  if (!EMAIL_PATTERN.test(email)) throw new HttpError(400, 'Format email tidak valid.');
  if (password.length < 6) {
    throw new HttpError(400, 'Password minimal 6 karakter.');
  }
  if (password.length > 128) {
    throw new HttpError(400, 'Password maksimal 128 karakter.');
  }

  const result = await withUsersLock(async () => {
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

  sendJson(res, 200, {
    token: signToken(result),
    user: publicUser(result),
  });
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
    sendJson(res, 200, { status: 'ok' });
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
    if (error instanceof HttpError) {
      sendJson(res, error.statusCode, { message: error.message });
      return;
    }
    console.error(`[server] ${req.method} ${req.url} gagal:`, error);
    sendJson(res, 500, { message: 'Terjadi kesalahan pada server.' });
  });
});

server.listen(PORT, HOST, () => {
  console.log(`NoteKu API server berjalan di http://${HOST}:${PORT}`);
  console.log(`  GET  /v1/config         -> ${CONFIG_FILE}`);
  console.log(`  POST /v1/auth/login     (pengguna: ${USERS_FILE})`);
  console.log(`  POST /v1/auth/register`);
  console.log(`  GET  /v1/health`);
  console.log(`  GET  /v1/version        -> ${VERSION_FILE}`);
  console.log(`  GET  /apk/<file>        -> ${APK_DIR}`);
  console.log('Produksi: pasang reverse proxy HTTPS dan set JWT_SECRET.');
});
