'use strict';

/**
 * Utilitas keamanan bersama untuk kedua entrypoint server NoteKu:
 *  - tanda tangan & verifikasi JWT HS256 (dengan `jti`, `iat`, `exp`),
 *  - pembatas percobaan login/register/AI (rate limit in-memory),
 *  - pembacaan header `Authorization: Bearer <token>`.
 */

const crypto = require('node:crypto');

function base64url(value) {
  return Buffer.from(value).toString('base64url');
}

/** Membuat JWT HS256 dengan `iat`, `exp`, dan `jti` acak. */
function signJwt(payload, secret, ttlSeconds) {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: 'HS256', typ: 'JWT' };
  const body = {
    ...payload,
    iat: now,
    exp: now + ttlSeconds,
    jti: crypto.randomBytes(8).toString('hex'),
  };
  const encodedHeader = base64url(JSON.stringify(header));
  const encodedPayload = base64url(JSON.stringify(body));
  const signature = crypto
    .createHmac('sha256', secret)
    .update(`${encodedHeader}.${encodedPayload}`)
    .digest('base64url');
  return `${encodedHeader}.${encodedPayload}.${signature}`;
}

/**
 * Memverifikasi tanda tangan, algoritma, dan masa berlaku token.
 * Mengembalikan payload bila valid, atau `null` bila tidak.
 */
function verifyJwt(token, secret, nowSeconds = Math.floor(Date.now() / 1000)) {
  if (typeof token !== 'string' || token.length === 0) return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  try {
    const header = JSON.parse(
      Buffer.from(parts[0], 'base64url').toString('utf8'),
    );
    if (!header || header.alg !== 'HS256') return null;

    const expected = crypto
      .createHmac('sha256', secret)
      .update(`${parts[0]}.${parts[1]}`)
      .digest();
    const actual = Buffer.from(parts[2], 'base64url');
    if (
      actual.length !== expected.length ||
      !crypto.timingSafeEqual(actual, expected)
    ) {
      return null;
    }

    const payload = JSON.parse(
      Buffer.from(parts[1], 'base64url').toString('utf8'),
    );
    if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
      return null;
    }
    if (typeof payload.exp !== 'number' || payload.exp <= nowSeconds) {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}

/** Mengambil token dari header `Authorization: Bearer <token>`. */
function extractBearer(req) {
  const raw = req && req.headers ? req.headers.authorization : null;
  if (typeof raw !== 'string') return null;
  const match = /^Bearer\s+(.+)$/i.exec(raw.trim());
  return match ? match[1].trim() : null;
}

/** Alamat IP klien untuk kunci rate limit (tanpa mempercayai X-Forwarded-For). */
function clientIp(req) {
  const address = req && req.socket && req.socket.remoteAddress;
  return typeof address === 'string' && address.length > 0 ? address : 'unknown';
}

/**
 * Pembatas percobaan sederhana di memori: maksimal `max` kegagalan per
 * `windowMs` untuk setiap kunci (mis. IP + email).
 */
class AttemptLimiter {
  constructor({ windowMs = 15 * 60 * 1000, max = 10 } = {}) {
    this.windowMs = windowMs;
    this.max = max;
    this.entries = new Map();
  }

  _prune(now) {
    if (this.entries.size < 256) return;
    for (const [key, entry] of this.entries) {
      if (entry.resetAt <= now) this.entries.delete(key);
    }
  }

  /** @returns {{blocked: boolean, retryAfterSeconds: number}} */
  check(key) {
    const now = Date.now();
    this._prune(now);
    const entry = this.entries.get(key);
    if (!entry || entry.resetAt <= now) {
      return { blocked: false, retryAfterSeconds: 0 };
    }
    if (entry.count >= this.max) {
      return {
        blocked: true,
        retryAfterSeconds: Math.max(1, Math.ceil((entry.resetAt - now) / 1000)),
      };
    }
    return { blocked: false, retryAfterSeconds: 0 };
  }

  /** Mencatat satu kegagalan dan memulai jendela baru bila sudah lewat. */
  fail(key) {
    const now = Date.now();
    const entry = this.entries.get(key);
    if (!entry || entry.resetAt <= now) {
      this.entries.set(key, { count: 1, resetAt: now + this.windowMs });
      return;
    }
    entry.count += 1;
  }

  reset(key) {
    this.entries.delete(key);
  }
}

module.exports = {
  AttemptLimiter,
  clientIp,
  extractBearer,
  signJwt,
  verifyJwt,
};
