# NoteKu Server (API Data + Login + AI + Update)

Server Node.js **tanpa dependensi npm** (`bcryptjs` di-vendor di
`vendor/bcrypt.js`) yang melayani konfigurasi data, autentikasi
(login/register/profil/validasi sesi), pembuatan kuis & flashcard dengan AI,
sekaligus manifest/APK pembaruan NoteKu (versi 1.2.0).

## Endpoint

| Metode | Path | Body | Respons |
| --- | --- | --- | --- |
| `GET` | `/v1/config` | – | `200` isi `api/data/config.json` |
| `POST` | `/v1/auth/login` | `{"email","password"}` | `200 {"token","user"}` · `401 {"message"}` · `429` |
| `POST` | `/v1/auth/register` | `{"nama","email","password"}` | `200 {"token","user"}` · `409 {"message"}` · `429` |
| `GET` | `/v1/auth/me` | Header `Authorization: Bearer <token>` | `200 {"user"}` · `401 {"message"}` |
| `PUT` | `/v1/auth/profile` | Header Bearer + `{"nama","email"}` | `200 {"user"}` · `409 {"message"}` |
| `POST` | `/v1/auth/logout` | Header Bearer (opsional) | `200 {"ok":true,"message":"Berhasil keluar."}` |
| `POST` | `/v1/ai/generate` | `{"type","text","count","title","course"}` | `200 {"source","model","items","warning"}` · `400`/`422` · `429` |
| `GET` | `/v1/health` (alias `/health`) | – | `200 {"status":"ok","version":"1.2.0","ai":{"configured","model","provider"}}` |
| `GET` | `/v1/version` | – | `200` isi `version.json` (versi 1.2.0, versionCode 2) |
| `GET` | `/apk/<nama-file>.apk` | – | berkas APK dari `apk/` |

- Password di-hash dengan bcrypt (10 rounds); token berupa JWT HS256 berisi
  `sub`, `email`, `nama`, `iat`, `exp`, dan `jti` (default 30 hari, atur
  `JWT_TTL_SECONDS`). Aplikasi Flutter memeriksa `exp` secara lokal agar bisa
  dibuka offline, lalu memvalidasi sesi ke `GET /v1/auth/me` saat online:
  respons `401` menghapus sesi dan kembali ke halaman login, sedangkan gagal
  jaringan mempertahankan sesi lokal.
- Rate limit sederhana per IP: login 10 percobaan / 15 menit, register 20 /
  jam, dan AI 30 / 10 menit (`429 {"message":...}`).
- `POST /v1/auth/logout` selalu membalas sukses; JWT bersifat stateless dan
  aplikasi menghapus token dari penyimpanan aman perangkat.
- `POST /v1/ai/generate`: `type` bernilai `quiz` atau `flashcards`, `text`
  200–12.000 karakter, `count` 1–20 (default 5), `title` dan `course`
  opsional. Server memanggil penyedia AI yang kompatibel dengan OpenAI Chat
  Completions (OpenAI, Groq, OpenRouter, Gemini, atau Ollama lokal) memakai
  variabel `NOTEKU_AI_*`. Bila AI belum dikonfigurasi atau gagal, server
  memakai generator heuristik lokal dan mengembalikan `source: "fallback"`
  beserta `warning`; bila AI berhasil, `source: "ai"` dan `model` terisi.
  Aplikasi tetap bisa membuat kuis offline dengan generator di perangkat.
- `GET /v1/config` membaca ulang `api/data/config.json` setiap permintaan,
  sehingga perubahan config langsung dilayani tanpa restart.
- CORS terbuka (`*`), preflight `OPTIONS`, dan `HEAD` didukung.
- Pesan error berbahasa Indonesia, misalnya `Email atau password salah.`,
  `Email sudah terdaftar. Silakan masuk.`, atau `Materi terlalu pendek. ...`.

## Akun terdaftar

Daftar akun dimulai kosong (`api/data/users.json` berisi `{"users":[]}`), tidak
ada akun bawaan. Pengguna baru mendaftar lewat tombol **Daftar** di aplikasi
atau `POST /v1/auth/register`; akun tersimpan sebagai hash bcrypt di berkas
tersebut. Jangan menaruh password asli di repositori.

## Menjalankan

```bash
cd server
node server.js          # default http://0.0.0.0:3000
# atau
npm start
```

Variabel lingkungan:

| Variabel | Default | Keterangan |
| --- | --- | --- |
| `PORT` | `3000` | Port HTTP |
| `HOST` | `0.0.0.0` | Alamat bind |
| `JWT_SECRET` | peringatan (dev) | **Wajib diisi acak di produksi** |
| `JWT_TTL_SECONDS` | `2592000` (30 hari) | Masa berlaku token |
| `NOTEKU_DATA_DIR` | `./api/data` | Lokasi `config.json` & `users.json` |
| `NOTEKU_AI_API_KEY` | – | API key AI (alias: `OPENAI_API_KEY`, `GROQ_API_KEY`, `OPENROUTER_API_KEY`, `GEMINI_API_KEY`). Bila kosong, AI memakai fallback lokal (kecuali base URL lokal). |
| `NOTEKU_AI_BASE_URL` | mengikuti key; default `https://api.openai.com/v1` | Base URL OpenAI-compatible, mis. `https://api.groq.com/openai/v1`, `https://openrouter.ai/api/v1`, `https://generativelanguage.googleapis.com/v1beta/openai`, atau Ollama `http://127.0.0.1:11434/v1`. |
| `NOTEKU_AI_MODEL` | `gpt-4o-mini` (menyesuaikan penyedia) | Nama model AI. |
| `NOTEKU_AI_TIMEOUT_MS` | `45000` | Batas waktu panggilan ke penyedia AI (minimal 1000 ms). |

Server otomatis memuat `server/.env` bila ada (format `KEY=VALUE`, lihat
`server/.env.example`); variabel environment shell/systemd yang sudah diset
tidak ditimpa. Berkas `.env` diabaikan git sehingga aman untuk menyimpan API key.

Contoh isi `server/.env` untuk Groq:

```dotenv
NOTEKU_AI_API_KEY=gsk_...
NOTEKU_AI_BASE_URL=https://api.groq.com/openai/v1
NOTEKU_AI_MODEL=openai/gpt-oss-120b
```

Atau langsung lewat environment saat menjalankan server:

```bash
NOTEKU_AI_API_KEY="gsk_..." \
NOTEKU_AI_BASE_URL="https://api.groq.com/openai/v1" \
NOTEKU_AI_MODEL="openai/gpt-oss-120b" \
JWT_SECRET="$(openssl rand -hex 32)" \
node server.js
```

Cek status AI lewat `GET /v1/health` (`ai.configured`). Tanpa konfigurasi AI,
endpoint `/v1/ai/generate` tetap berfungsi dengan generator lokal
(`source: "fallback"`).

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
curl -X PUT http://127.0.0.1:3000/v1/auth/profile \
  -H 'Authorization: Bearer <TOKEN>' -H 'Content-Type: application/json' \
  -d '{"nama":"Budi","email":"budi@kampus.ac.id"}'
curl -X POST http://127.0.0.1:3000/v1/ai/generate \
  -H 'Content-Type: application/json' \
  -d '{"type":"flashcards","text":"<teks materi minimal 200 karakter>","count":5}'
```

Ada juga entrypoint API mandiri di `api/server.js` (memakai `npm install`
untuk `bcryptjs`, tanpa endpoint APK/version); keduanya membaca berkas data
yang sama di `api/data/`.

## Mengubah konfigurasi data (tanpa rebuild APK)

Edit `api/data/config.json`:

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

1. Ubah nilai yang diinginkan, misalnya `features.aiGeneration` menjadi `false`.
2. **Naikkan `configVersion`** (misal `2` → `3`). Aplikasi hanya menerapkan
   config server yang `configVersion`-nya lebih besar dari yang tersimpan di
   perangkat (`SharedPreferences` key `remote_config`).
3. Tanpa restart server; perubahan dipakai saat APK dibuka berikutnya.
   Jika offline/server mati dalam 3 detik, aplikasi memakai config lokal
   terakhir dan tetap bisa dibuka.

Efek field: `features.quizFromPdf` menyembunyikan/menampilkan pintu masuk kuis
dari PDF (Dashboard, banner, tab Kuis, Upload Materi); `features.aiGeneration`
mengaktifkan tombol "Buat Kuis dengan AI" dan banner "Buat Flashcard dengan AI";
`defaults.quizQuestionCount` menjadi pilihan awal jumlah soal;
`defaults.aiFlashcardCount` menjadi jumlah awal flashcard AI; `content.welcomeMessage`
subjudul sapaan Dashboard; `content.bannerText` judul banner kuis;
`content.releaseNotes` catatan rilis di dialog Tentang; `ui.primaryColor` warna
primer tema; `ui.showBanner` menampilkan/menyembunyikan banner kuis.

## Deploy ke `/var/www/noteku`

Di mesin ini `/var/www` dimiliki root dan `sudo` tanpa password tidak tersedia,
jadi penyalinan dilakukan manual dengan hak akses admin:

```bash
# dari root proyek noteku/
sudo mkdir -p /var/www/noteku
sudo rm -rf /var/www/noteku/server
sudo cp -r server/. /var/www/noteku/
sudo rm -rf /var/www/noteku/node_modules /var/www/noteku/api/node_modules
sudo chown -R www-data:www-data /var/www/noteku

# data dapat diedit di:
#   /var/www/noteku/api/data/config.json
#   /var/www/noteku/api/data/users.json
```

Contoh unit systemd (`/etc/systemd/system/noteku-api.service`):

```ini
[Unit]
Description=NoteKu API
After=network.target

[Service]
WorkingDirectory=/var/www/noteku
ExecStart=/usr/bin/node /var/www/noteku/server.js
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

Pastikan `www-data` dapat menulis ke `/var/www/noteku/api/data/users.json`
(atau direktori `data/`) bila pendaftaran pengguna baru diaktifkan.

## Menghubungkan APK

```bash
# emulator Android (default http://10.0.2.2:3000)
flutter run

# perangkat fisik satu Wi-Fi dengan server (tanpa kabel USB)
flutter run --dart-define=API_BASE_URL=http://192.168.1.2:3000

# perangkat fisik via adb reverse tcp:3000 tcp:3000
# (hanya selama kabel USB terpasang; putus USB = koneksi server hilang)
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000

# produksi/perangkat fisik mandiri (wajib HTTPS yang bisa dijangkau ponsel)
flutter build apk --release \
  --dart-define=API_BASE_URL=https://api.noteku.com
```

> Untuk menguji tanpa USB saat ponsel memakai data seluler, server lokal harus
> diekspos ke internet, misalnya dengan Cloudflare Tunnel
> (`cloudflared tunnel --url http://127.0.0.1:3000`) atau ngrok, lalu bangun
> ulang APK dengan `--dart-define=API_BASE_URL=https://<url-publik>`. Alamat
> `10.0.2.2:3000` (default) hanya untuk emulator, dan `127.0.0.1:3000` hanya
> bekerja bersama `adb reverse` selama USB terpasang.

`android/app/src/main/res/xml/network_security_config.xml` saat ini mengizinkan
cleartext HTTP untuk pengembangan lokal; untuk produksi gunakan reverse proxy
TLS (Nginx/Caddy/Cloudflare Tunnel) lalu setel `cleartextTrafficPermitted="false"`
dan `usesCleartextTraffic="false"` di manifest.

---

## Catatan pembaruan APK

Server ini juga masih melayani `GET /v1/version` dan `GET /apk/<file>.apk`
dari `version.json` + folder `apk/`. Manifest saat ini menunjuk rilis **1.2.0**
(`versionCode` 2, `noteku-v1.2.0.apk`); bangun APK rilis dengan
`flutter build apk --release`, salin ke `apk/noteku-v1.2.0.apk`, lalu perbarui
`sha256` dan `fileSize` di `version.json` serta `api/data/version.json`.
Alur startup NoteKu tidak mengunduh/memaksa APK; gate pembaruan memakai
sinkronisasi config data maksimal 3 detik + pemeriksaan sesi login. Rilis
1.0.0 sebelumnya masih tersedia sebagai arsip di `apk/noteku-v1.0.0.apk`.
