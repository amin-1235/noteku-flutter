'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  AttemptLimiter,
  extractBearer,
  signJwt,
  verifyJwt,
} = require('../lib/security.js');

test('signJwt menghasilkan token yang bisa diverifikasi', () => {
  const token = signJwt({ sub: 'u1', email: 'ain@noteku.com' }, 'rahasia', 3600);
  const payload = verifyJwt(token, 'rahasia');
  assert.ok(payload);
  assert.equal(payload.sub, 'u1');
  assert.equal(payload.email, 'ain@noteku.com');
  assert.equal(typeof payload.jti, 'string');
  assert.ok(payload.exp > payload.iat);
});

test('verifyJwt menolak token kedaluwarsa, salah secret, dan termodifikasi', () => {
  const token = signJwt({ sub: 'u1' }, 'rahasia', 60);
  const now = Math.floor(Date.now() / 1000) + 61;
  assert.equal(verifyJwt(token, 'rahasia', now), null);
  assert.equal(verifyJwt(token, 'secret-lain'), null);
  const parts = token.split('.');
  const tampered = `${parts[0]}.${parts[1]}.${parts[2].slice(0, -2)}xx`;
  assert.equal(verifyJwt(tampered, 'rahasia'), null);
  assert.equal(verifyJwt('bukan-jwt', 'rahasia'), null);
  assert.equal(verifyJwt('', 'rahasia'), null);
});

test('extractBearer membaca header Authorization', () => {
  assert.equal(
    extractBearer({ headers: { authorization: 'Bearer abc.def.ghi' } }),
    'abc.def.ghi',
  );
  assert.equal(
    extractBearer({ headers: { authorization: 'bearer token123' } }),
    'token123',
  );
  assert.equal(extractBearer({ headers: {} }), null);
  assert.equal(extractBearer({ headers: { authorization: 'Basic xyz' } }), null);
});

test('AttemptLimiter memblokir setelah batas dan reset setelah jendela', () => {
  const limiter = new AttemptLimiter({ windowMs: 1000, max: 2 });
  assert.equal(limiter.check('ip|email').blocked, false);
  limiter.fail('ip|email');
  limiter.fail('ip|email');
  const blocked = limiter.check('ip|email');
  assert.equal(blocked.blocked, true);
  assert.ok(blocked.retryAfterSeconds >= 1);
  assert.equal(limiter.check('ip|lain').blocked, false);

  limiter.reset('ip|email');
  assert.equal(limiter.check('ip|email').blocked, false);
});
