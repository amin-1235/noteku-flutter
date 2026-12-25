'use strict';

/**
 * NoteKu API server (tanpa framework, hanya `bcryptjs` untuk hash password).
 *
 * Endpoint:
 *   POST /v1/auth/login     { email, password }             -> 200 { token, user }
 *   POST /v1/auth/register  { nama, email, password }       -> 200 { token, user }
 *   GET  /v1/config         konfigurasi data aplikasi       -> 200 { ... }
 *   GET  /v1/version        manifest versi (opsional)       -> 200 { ... }
 *   GET  /v1/health         cek kesehatan server            -> 200 { status: 'ok' }
 *
 * Data disimpan sebagai berkas JSON di `data/` (dapat diubah tanpa restart):
 *   data/config.json  -> dibaca ulang pada setiap GET /v1/config
 *   data/users.json   -> akun terdaftar (password di-hash bcrypt)
 *   data/version.json -> manifest versi opsional
 *
 * Konfigurasi lingkungan:
 *   PORT            (default 3000)
 *   HOST            (default 0.0.0.0)
 *   JWT_SECRET      (wajib diisi di produksi; default hanya untuk lokal)
 *   NOTEKU_DATA_DIR (default: ./data di sebelah server.js)
 */

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const bcrypt = require('bcryptjs');

const PORT = Number.parseInt(process.env.PORT || '3000', 10);
const HOST = process.env.HOST || '0.0.0.0';
const DATA_DIR = process.env.NOTEKU_DATA_DIR || path.join(__dirname, 'data');
const CONFIG_FILE = path.join(DATA_DIR, 'config.json');
const USERS_FILE = path.join(DATA_DIR, 'users.json');
const VERSION_FILE = path.join(DATA_DIR, 'version.json');

const DEFAULT_JWT_SECRET = 'noteku-dev-secret-ganti-di-produksi';
const JWT_SECRET = process.env.JWT_SECRET || DEFAULT_JWT_SECRET;
const TOKEN_TTL_SECONDS = 7 * 24 * 60 * 60; // 7 hari
const BCRYPT_ROUNDS = 10;
const MAX_BODY_BYTES = 64 * 1024; // 64 KB
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function sendJson(res, status, payload) {
  if (res.writableEnded) return;
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type,Authorization',
  });
  res.end(body);
}

function readJsonFile(filePath, { optional = false, fallback = null } = {}) {
  let raw;
  try {
    raw = fs.readFileSync(filePath, 'utf8');
  } catch (error) {
    if (error && error.code === 'ENOENT' && (optional || fallback !== null)) {
      return fallback;
    }
    if (error && error.code === 'ENOENT') {
      throw new HttpError(404, 'Berkas data server tidak ditemukan.');
    }
    throw error;
  }
  try {
    return JSON.parse(raw);
  } catch (error) {
    throw new HttpError(500, 'Berkas data server tidak berisi JSON yang valid.');
  }
}

function writeJsonFile(filePath, data) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  const tmpPath = `${filePath}.tmp-${process.pid}-${Date.now()}`;
  fs.writeFileSync(tmpPath, `${JSON.stringify(data, null, 2)}\n`, 'utf8');
  fs.renameSync(tmpPath, filePath);
}

function readUsers() {
  const parsed = readJsonFile(USERS_FILE, { fallback: [] });
  // Seed berupa array; pendaftaran lewat server gabungan (../server.js)
  // menyimpan bentuk { "users": [...] }. Keduanya diterima agar data bisa
  // dipakai oleh kedua entrypoint.
  const users = Array.isArray(parsed)
    ? parsed
    : parsed && Array.isArray(parsed.users)
      ? parsed.users
      : null;
  if (!users) {
    throw new HttpError(500, 'Berkas users.json harus berisi daftar pengguna.');
  }
  return users;
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let settled = false;

    function fail(error) {
      if (settled) return;
      settled = true;
      reject(error);
    }

    req.on('data', (chunk) => {
      if (settled) return;
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        fail(new HttpError(413, 'Body permintaan terlalu besar.'));
        req.resume();
        return;
      }
      chunks.push(chunk);
    });

    req.on('end', () => {
      if (settled) return;
      settled = true;
      if (size === 0) {
        resolve({});
        return;
      }
      try {
        const parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
        if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
          throw new Error('bukan objek');
        }
        resolve(parsed);
      } catch (_) {
        reject(new HttpError(400, 'Body harus berupa JSON yang valid.'));
      }
    });

    req.on('error', (error) => fail(error));
  });
}

function encodeBase64Url(value) {
  return Buffer.from(value).toString('base64url');
}

/** Creates an HS256 JWT. The Flutter client checks the `exp` claim locally. */
function signToken(user) {
  const now = Math.floor(Date.now() / 1000);
  const header = encodeBase64Url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payload = encodeBase64Url(
    JSON.stringify({
      sub: user.id,
      nama: user.nama,
      email: user.email,
      iat: now,
      exp: now + TOKEN_TTL_SECONDS,
    }),
  );
  const signingInput = `${header}.${payload}`;
  const signature = crypto
    .createHmac('sha256', JWT_SECRET)
    .update(signingInput)
    .digest('base64url');
  return `${signingInput}.${signature}`;
}

function publicUser(user) {
  return {
    id: user.id,
    nama: user.nama,
    email: user.email,
  };
}

function normalizeEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

function displayNama(value) {
  return typeof value === 'string' ? value.trim() : '';
}

function checkPassword(passwordHash, password) {
  if (typeof passwordHash !== 'string' || passwordHash.length === 0) {
    return false;
  }
  try {
    return bcrypt.compareSync(password, passwordHash);
  } catch (error) {
    console.error('Gagal memverifikasi hash password:', error.message);
    return false;
  }
}

async function handleLogin(req, res) {
  const body = await readJsonBody(req);
  const email = normalizeEmail(body.email);
  const password = typeof body.password === 'string' ? body.password : '';

  if (!email || !password) {
    throw new HttpError(400, 'Email dan password wajib diisi.');
  }
  if (!EMAIL_PATTERN.test(email)) {
    throw new HttpError(400, 'Format email tidak valid.');
  }

  const users = readUsers();
  const user = users.find(
    (item) => normalizeEmail(item && item.email) === email,
  );
  if (!user || !checkPassword(user.passwordHash, password)) {
    throw new HttpError(401, 'Email atau password salah.');
  }

  sendJson(res, 200, { token: signToken(user), user: publicUser(user) });
}

async function handleRegister(req, res) {
  const body = await readJsonBody(req);
  const nama = displayNama(body.nama);
  const email = normalizeEmail(body.email);
  const password = typeof body.password === 'string' ? body.password : '';

  if (!nama) {
    throw new HttpError(400, 'Nama wajib diisi.');
  }
  if (!email) {
    throw new HttpError(400, 'Email wajib diisi.');
  }
  if (!EMAIL_PATTERN.test(email)) {
    throw new HttpError(400, 'Format email tidak valid.');
  }
  if (password.length < 6) {
    throw new HttpError(400, 'Password minimal 6 karakter.');
  }

  // read/write dilakukan sinkron tanpa await di antaranya sehingga dua
  // pendaftaran tidak dapat menimpa satu sama lain di event loop Node.
  const users = readUsers();
  if (users.some((item) => normalizeEmail(item && item.email) === email)) {
    throw new HttpError(409, 'Email sudah terdaftar. Silakan masuk.');
  }

  const user = {
    id: crypto.randomUUID(),
    nama,
    email,
    passwordHash: bcrypt.hashSync(password, BCRYPT_ROUNDS),
    createdAt: new Date().toISOString(),
  };
  users.push(user);
  writeJsonFile(USERS_FILE, users);

  sendJson(res, 200, { token: signToken(user), user: publicUser(user) });
}

async function handleRequest(req, res) {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type,Authorization',
      'Access-Control-Max-Age': '86400',
    });
    res.end();
    return;
  }

  let pathname;
  try {
    pathname = new URL(req.url || '/', 'http://localhost').pathname;
  } catch (_) {
    throw new HttpError(400, 'URL tidak valid.');
  }
  pathname = pathname.replace(/\/+$/, '') || '/';

  if (pathname === '/v1/health') {
    if (req.method !== 'GET') throw new HttpError(405, 'Metode tidak didukung.');
    sendJson(res, 200, { status: 'ok' });
    return;
  }

  if (pathname === '/v1/config') {
    if (req.method !== 'GET') throw new HttpError(405, 'Metode tidak didukung.');
    // Dibaca ulang tiap permintaan agar perubahan config.json langsung aktif.
    const config = readJsonFile(CONFIG_FILE);
    sendJson(res, 200, config);
    return;
  }

  if (pathname === '/v1/version') {
    if (req.method !== 'GET') throw new HttpError(405, 'Metode tidak didukung.');
    const version = readJsonFile(VERSION_FILE, { optional: true });
    if (version === null) {
      throw new HttpError(404, 'Manifest versi tidak tersedia.');
    }
    sendJson(res, 200, version);
    return;
  }

  if (pathname === '/v1/auth/login') {
    if (req.method !== 'POST') throw new HttpError(405, 'Metode tidak didukung.');
    await handleLogin(req, res);
    return;
  }

  if (pathname === '/v1/auth/register') {
    if (req.method !== 'POST') throw new HttpError(405, 'Metode tidak didukung.');
    await handleRegister(req, res);
    return;
  }

  throw new HttpError(404, 'Endpoint tidak ditemukan.');
}

const server = http.createServer((req, res) => {
  handleRequest(req, res).catch((error) => {
    if (error instanceof HttpError) {
      sendJson(res, error.status, { message: error.message });
      return;
    }
    console.error('Kesalahan server:', error);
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
  console.log(`NoteKu API berjalan di http://${HOST}:${PORT}`);
  console.log(`Data dir: ${DATA_DIR}`);
  console.log(`Config  : ${CONFIG_FILE}`);
  console.log(`Users   : ${USERS_FILE}`);
});
