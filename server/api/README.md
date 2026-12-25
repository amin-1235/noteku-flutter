# NoteKu API Server (entrypoint mandiri)

API Node.js (versi 1.2.0) untuk kebutuhan **auto update by data + login + AI**
NoteKu. Semua data disimpan sebagai berkas JSON sehingga bisa diubah di server
tanpa membangun ulang APK.

> Server gabungan yang juga melayani `/v1/version` dan `/apk/*` tanpa dependensi
> npm ada di `../server.js` dan membaca berkas data yang sama di folder
> `data/` ini. Lihat `../README.md` untuk deploy ke `/var/www/noteku`.

## Endpoint

| Metode | Path | Body | Respons sukses |
| --- | --- | --- | --- |
| `POST` | `/v1/auth/login` | `{"email":"...","password":"..."}` | `200 {"token":"...","user":{"id","nama","email"}}` |
| `POST` | `/v1/auth/register` | `{"nama":"...","email":"...","password":"..."}` | `200 {"token":"...","user":{"id","nama","email"}}` |
| `GET` | `/v1/auth/me` | Header `Authorization: Bearer <token>` | `200 {"user":{"id","nama","email"}}` |
| `PUT` | `/v1/auth/profile` | Header Bearer + `{"nama":"...","email":"..."}` | `200 {"user":{"id","nama","email"}}` |
| `POST` | `/v1/auth/logout` | Header Bearer (opsional) | `200 {"ok":true,"message":"Berhasil keluar."}` |
| `POST` | `/v1/ai/generate` | `{"type":"quiz"\|"flashcards","text":"...","count":5,"title":"...","course":"..."}` | `200 {"source":"ai"\|"fallback","model","items","warning"}` |
| `GET` | `/v1/config` | – | `200` isi `data/config.json` |
| `GET` | `/v1/version` | – | `200` isi `data/version.json` (versi 1.2.0, versionCode 2) |
| `GET` | `/v1/health` | – | `200 {"status":"ok","version":"1.2.0","ai":{"configured","model","provider"}}` |

- Password di-hash dengan **bcrypt** (`bcryptjs`, 10 rounds).
- Token berupa **JWT HS256** (`node:crypto`) berisi `sub`, `nama`, `email`,
  `iat`, `exp`, dan `jti` (default 30 hari, atur `JWT_TTL_SECONDS`). Aplikasi
  Flutter memeriksa klaim `exp` agar bisa dibuka offline, lalu memvalidasi sesi
  ke `GET /v1/auth/me` saat online; `401` menghapus sesi lokal, sedangkan gagal
  jaringan mempertahankan sesi.
- Rate limit per IP: login 10 / 15 menit, register 20 / jam, AI 30 / 10 menit.
- `POST /v1/ai/generate`: `type` `quiz`/`flashcards`, `text` 200–12.000
  karakter, `count` 1–20. Server memanggil penyedia OpenAI-compatible dari
  environment; jika belum dikonfigurasi/gagal, server memakai generator lokal
  dengan `source: "fallback"` dan `warning`.
- Respons error memakai `{"message":"..."}` dan pesan berbahasa Indonesia,
  misalnya `401 Email atau password salah.`, `409 Email sudah terdaftar.
  Silakan masuk.`, atau `400 Password minimal 6 karakter.`.
- `GET /v1/config` membaca ulang `data/config.json` pada setiap permintaan,
  jadi perubahan konfigurasi langsung dilayani tanpa restart.
- CORS terbuka (`*`) dan preflight `OPTIONS` didukung.

## Akun terdaftar

Daftar akun dimulai kosong (`data/users.json` berisi `{"users":[]}`), tidak ada
akun bawaan. Pengguna baru mendaftar lewat tombol **Daftar** di aplikasi atau
`POST /v1/auth/register`; akun tersimpan sebagai hash bcrypt di
`data/users.json`. Jangan menaruh password asli di repositori.

## Menjalankan

```bash
cd server/api
npm install
npm start
# default: http://0.0.0.0:3000
```

Variabel lingkungan:

| Variabel | Default | Keterangan |
| --- | --- | --- |
| `PORT` | `3000` | Port HTTP API |
| `HOST` | `0.0.0.0` | Alamat bind |
| `JWT_SECRET` | **wajib di produksi** | Kunci HMAC-SHA256 untuk menandatangani token |
| `JWT_TTL_SECONDS` | `2592000` (30 hari) | Masa berlaku token |
| `NOTEKU_DATA_DIR` | `./data` | Lokasi `config.json`, `users.json`, `version.json` |
| `NOTEKU_AI_API_KEY` | – | API key AI (alias: `OPENAI_API_KEY`, `GROQ_API_KEY`, `OPENROUTER_API_KEY`, `GEMINI_API_KEY`). Kosong = fallback lokal (kecuali base URL lokal). |
| `NOTEKU_AI_BASE_URL` | mengikuti key; default `https://api.openai.com/v1` | Base URL OpenAI-compatible (OpenAI/Groq/OpenRouter/Gemini/Ollama `http://127.0.0.1:11434/v1`). |
| `NOTEKU_AI_MODEL` | `gpt-4o-mini` (menyesuaikan penyedia) | Nama model AI. |
| `NOTEKU_AI_TIMEOUT_MS` | `45000` | Batas waktu panggilan AI (minimal 1000 ms). |

Entrypoint ini otomatis memuat `../.env` (berkas `.env` bersama di folder
`server/`, lihat `../.env.example`) lalu `./.env` bila ada. Variabel environment
yang sudah diset tidak ditimpa; `.env` diabaikan git.

Contoh:

```bash
JWT_SECRET="$(openssl rand -hex 32)" PORT=3000 npm start

# dengan penyedia AI, mis. Groq (bisa juga ditulis di ../.env)
NOTEKU_AI_API_KEY="gsk_..." \
  NOTEKU_AI_BASE_URL="https://api.groq.com/openai/v1" \
  NOTEKU_AI_MODEL="openai/gpt-oss-120b" \
  JWT_SECRET="$(openssl rand -hex 32)" PORT=3000 npm start
```

Uji cepat:

```bash
curl http://127.0.0.1:3000/v1/health
curl http://127.0.0.1:3000/v1/config

# belum ada akun bawaan: daftar dulu akun baru
curl -X POST http://127.0.0.1:3000/v1/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"nama":"Budi","email":"budi@kampus.ac.id","password":"rahasia123"}'

curl -X POST http://127.0.0.1:3000/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"budi@kampus.ac.id","password":"rahasia123"}'

# ganti <TOKEN> dengan token hasil login/register
curl http://127.0.0.1:3000/v1/auth/me -H 'Authorization: Bearer <TOKEN>'
curl -X POST http://127.0.0.1:3000/v1/ai/generate \
  -H 'Content-Type: application/json' \
  -d '{"type":"quiz","text":"<teks materi minimal 200 karakter>","count":5}'
```

## Konfigurasi data (`data/config.json`)

```json
{
  "configVersion": 2,
  "features": {
    "quizFromPdf": true,
    "flashcardFlip": true,
    "reminderV2": true,
    "darkModeDefault": false,
    "aiGeneration": true
  },
  "defaults": {
    "quizQuestionCount": 10,
    "aiFlashcardCount": 5,
    "reminderTime": "19:00",
    "maxMaterials": 50
  },
  "content": {
    "welcomeMessage": "Siap belajar hari ini?",
    "bannerText": "Kuis & Flashcard Otomatis dengan AI!",
    "releaseNotes": "Rilis 1.2.0: login lebih aman, indikator status server, serta pembuatan kuis dan flashcard dengan AI."
  },
  "ui": {
    "primaryColor": "#7C3AED",
    "showBanner": true
  }
}
```

Efek di aplikasi:

- `features.quizFromPdf`: menampilkan/menyembunyikan pintu masuk kuis dari PDF
  (akses cepat Dashboard, banner kuis, tab Kuis, Upload Materi). Kuis yang
  sudah tersimpan tetap dapat dikerjakan.
- `features.aiGeneration`: mengaktifkan tombol "Buat Kuis dengan AI" di setup
  kuis dan banner "Buat Flashcard dengan AI". Bila `false`, kuis memakai
  generator offline dan flashcard hanya dibuat manual.
- `defaults.quizQuestionCount`: pilihan awal jumlah soal di layar setup kuis.
- `defaults.aiFlashcardCount`: jumlah awal kartu pada layar flashcard AI.
- `content.welcomeMessage`: subjudul sapaan di Dashboard.
- `content.bannerText`: judul banner kuis di Dashboard/tab Kuis.
- `content.releaseNotes`: catatan rilis di dialog Tentang.
- `ui.primaryColor`: warna primer tema aplikasi.
- `ui.showBanner`: menampilkan/menyembunyikan banner kuis.

Cara mengubah konfigurasi **tanpa membangun ulang APK**:

1. Edit `data/config.json` (di deployment: `/var/www/noteku/api/data/config.json`).
2. **Naikkan `configVersion`** (misalnya `2` → `3`). Aplikasi hanya menerapkan
   konfigurasi server yang `configVersion`-nya lebih besar dari yang tersimpan
   di perangkat (`SharedPreferences` key `remote_config`).
3. Tidak perlu restart server; `GET /v1/config` membaca berkas setiap request.
4. Konfigurasi baru dipakai aplikasi pada pengecekan config saat APK dibuka
   berikutnya. Jika offline/server mati dalam 3 detik, aplikasi tetap memakai
   konfigurasi lokal terakhir.

## Deploy ke `/var/www/noteku/api`

Di mesin ini `/var/www` dimiliki root dan `sudo` tanpa password tidak tersedia,
sehingga penyalinan dilakukan manual dengan hak akses admin:

```bash
# dari root proyek noteku/
sudo mkdir -p /var/www/noteku
sudo rm -rf /var/www/noteku/api
sudo cp -r server/api /var/www/noteku/api
sudo chown -R www-data:www-data /var/www/noteku/api
sudo -u www-data bash -c 'cd /var/www/noteku/api && npm ci --omit=dev'

# uji manual
sudo -u www-data env PORT=3000 JWT_SECRET='ganti-dengan-rahasia-acak' \
  node /var/www/noteku/api/server.js
```

Konfigurasi ada di `/var/www/noteku/api/data/config.json`, akun di
`/var/www/noteku/api/data/users.json`. Pastikan user service (`www-data`) punya
izin tulis pada `data/` jika pendaftaran pengguna baru diaktifkan.

Contoh unit systemd (`/etc/systemd/system/noteku-api.service`):

```ini
[Unit]
Description=NoteKu API
After=network.target

[Service]
WorkingDirectory=/var/www/noteku/api
ExecStart=/usr/bin/node /var/www/noteku/api/server.js
User=www-data
Environment=PORT=3000
Environment=JWT_SECRET=ganti-dengan-rahasia-acak
Restart=always

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now noteku-api
curl http://127.0.0.1:3000/v1/health
```

## Menghubungkan APK

Base URL API diatur saat kompilasi lewat `--dart-define=API_BASE_URL=...`
(default `http://10.0.2.2:3000` untuk emulator Android yang mengarah ke host):

```bash
# emulator Android + server lokal di mesin yang sama
flutter run

# perangkat fisik satu Wi-Fi dengan server (tanpa kabel USB)
flutter run --dart-define=API_BASE_URL=http://192.168.1.2:3000

# perangkat fisik via `adb reverse tcp:3000 tcp:3000`
# (hanya selama kabel USB terpasang; putus USB = koneksi server hilang)
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000

# produksi/perangkat fisik mandiri (wajib HTTPS yang bisa dijangkau ponsel)
flutter build apk --release \
  --dart-define=API_BASE_URL=https://api.noteku.com
```

> Jangan memakai `10.0.2.2` atau `127.0.0.1` + `adb reverse` untuk ponsel fisik
> tanpa kabel USB: keduanya tidak bisa dijangkau lewat kuota/data seluler.
> Ekspos server ke internet (VPS/domain, atau sementara dengan
> `cloudflared tunnel --url http://127.0.0.1:3000` / ngrok), lalu bangun ulang
> APK dengan URL HTTPS publik tersebut.

`android/app/src/main/res/xml/network_security_config.xml` saat ini mengizinkan
HTTP cleartext untuk semua host (`cleartextTrafficPermitted="true"`) demi
kemudahan pengembangan lokal. Untuk produksi, letakkan API di belakang reverse
proxy TLS (Nginx, Caddy, Cloudflare Tunnel, dsb.), arahkan `API_BASE_URL` ke
domain HTTPS, lalu setel `cleartextTrafficPermitted="false"` dan
`usesCleartextTraffic="false"`.
Gunakan `JWT_SECRET` acak yang sama di semua instance; tanpa itu, semua token
menjadi tidak valid saat server di-restart dengan secret berbeda.
