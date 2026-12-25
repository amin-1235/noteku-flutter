'use strict';

/**
 * Minimal `.env` loader (tanpa dependensi npm).
 *
 * Format yang didukung per baris:
 *   KEY=value
 *   export KEY="value dengan spasi"
 *   # komentar
 *
 * Variabel yang sudah ada di `process.env` tidak ditimpa, sehingga nilai dari
 * environment shell/systemd selalu menang atas isi berkas `.env`.
 */

const fs = require('node:fs');

const KEY_PATTERN = /^[A-Za-z_][A-Za-z0-9_]*$/;

function parseEnvContent(content) {
  const parsed = {};
  for (const rawLine of String(content).split(/\r?\n/)) {
    let line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    if (line.startsWith('export ')) line = line.slice(7).trim();
    const separator = line.indexOf('=');
    if (separator <= 0) continue;
    const key = line.slice(0, separator).trim();
    if (!KEY_PATTERN.test(key)) continue;
    let value = line.slice(separator + 1).trim();
    const quoted =
      value.length >= 2 &&
      ((value.startsWith('"') && value.endsWith('"')) ||
        (value.startsWith("'") && value.endsWith("'")));
    if (quoted) {
      value = value.slice(1, -1);
    } else {
      const commentIndex = value.indexOf(' #');
      if (commentIndex >= 0) value = value.slice(0, commentIndex).trim();
    }
    parsed[key] = value;
  }
  return parsed;
}

/**
 * Memuat berkas `.env` ke `env` tanpa menimpa variabel yang sudah diset.
 * Mengembalikan `true` bila berkas ditemukan, `false` bila tidak ada.
 */
function loadEnvFile(filePath, env = process.env) {
  let content;
  try {
    content = fs.readFileSync(filePath, 'utf8');
  } catch (error) {
    if (error && error.code !== 'ENOENT') {
      console.error(`[env] gagal membaca ${filePath}: ${error.message}`);
    }
    return false;
  }
  const parsed = parseEnvContent(content);
  for (const [key, value] of Object.entries(parsed)) {
    if (env[key] === undefined || env[key] === '') env[key] = value;
  }
  return true;
}

module.exports = { parseEnvContent, loadEnvFile };
