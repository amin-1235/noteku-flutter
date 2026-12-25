'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const { parseEnvContent, loadEnvFile } = require('../lib/env.js');

test('parseEnvContent membaca komentar, export, kutip, dan komentar inline', () => {
  const parsed = parseEnvContent(`
# komentar
NOTEKU_AI_API_KEY=rahasia
export NOTEKU_AI_MODEL="openai/gpt-oss-120b"
NOTEKU_AI_TIMEOUT_MS=45000 # ms
QUOTED_SINGLE='nilai dengan spasi'
BARIS_TIDAK_VALID
1ANGKA=tidak-dipakai
`);
  assert.deepEqual(parsed, {
    NOTEKU_AI_API_KEY: 'rahasia',
    NOTEKU_AI_MODEL: 'openai/gpt-oss-120b',
    NOTEKU_AI_TIMEOUT_MS: '45000',
    QUOTED_SINGLE: 'nilai dengan spasi',
  });
});

test('loadEnvFile memuat .env tanpa menimpa environment yang sudah diset', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'noteku-env-'));
  const file = path.join(dir, '.env');
  fs.writeFileSync(
    file,
    'NOTEKU_AI_API_KEY=dari-file\nNOTEKU_AI_MODEL=dari-file\n',
  );
  const env = { NOTEKU_AI_MODEL: 'dari-shell' };
  try {
    assert.equal(loadEnvFile(file, env), true);
    assert.equal(env.NOTEKU_AI_API_KEY, 'dari-file');
    assert.equal(env.NOTEKU_AI_MODEL, 'dari-shell');
    assert.equal(loadEnvFile(path.join(dir, 'tidak-ada.env'), env), false);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
