# NoteKu Server (API Data + Login + Update)

Server Node.js **tanpa dependensi npm** (`bcryptjs` di-vendor di
`vendor/bcrypt.js`) yang melayani konfigurasi data, autentikasi, sekaligus
manifest/APK pembaruan NoteKu.

## Endpoint

| Metode | Path | Body | Respons |
| --- | --- | --- | --- |
| `GET` | `/v1/config` | – | `200` isi `api/data/config.json` |
| `POST` | `/v1/auth/login` | `{"email","password"}` | `200 {"token","user"}` · `401 {"message"}` |
| `POST` | `/v1/auth/register` | `{"nama","email","password"}` | `200 {"token","user"}` · `409 {"message"}` |
| `GET` | `/v1/health` (alias `/health`) | – | `200 {"status":"ok"}` |
| `GET` | `/v1/version` | – | `200` isi `version.json` |
| `GET` | `/apk/<nama-file>.apk` | – | berkas APK dari `apk/` |

- Password di-hash dengan bcrypt (10 rounds); token berupa JWT HS256 berisi
  `sub`, `email`, `nama`, `iat`, `exp` (default 30 hari, atur
  `JWT_TTL_SECONDS`). Aplikasi Flutter memeriksa `exp` sebelum menganggap sesi
  masih berlaku.
- `GET /v1/config` membaca ulang `api/data/config.json` setiap permintaan,
  sehingga perubahan config langsung dilayani tanpa restart.
- CORS terbuka (`*`), preflight `OPTIONS`, dan `HEAD` didukung.
- Pesan error berbahasa Indonesia, misalnya `Email atau password salah.` atau
  `Email sudah terdaftar. Silakan masuk.`.

## Akun seed

`api/data/users.json` berisi akun contoh (password dalam bentuk hash bcrypt):

| Nama | Email | Password |
| --- | --- | --- |
| Ain | `ain@noteku.com` | `password123` |

Pendaftaran baru lewat `POST /v1/auth/register` menambahkan pengguna ke berkas
tersebut. Ganti akun/password ini sebelum produksi.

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

Uji cepat:

```bash
curl http://127.0.0.1:3000/v1/health
curl http://127.0.0.1:3000/v1/config

curl -X POST http://127.0.0.1:3000/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"ain@noteku.com","password":"password123"}'

curl -X POST http://127.0.0.1:3000/v1/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"nama":"Budi","email":"budi@kampus.ac.id","password":"rahasia123"}'
```

Ada juga entrypoint API mandiri di `api/server.js` (memakai `npm install`
untuk `bcryptjs`, tanpa endpoint APK/version); keduanya membaca berkas data
yang sama di `api/data/`.

## Mengubah konfigurasi data (tanpa rebuild APK)

Edit `api/data/config.json`:

```json
{
  "configVersion": 1,
  "features": {
    "quizFromPdf": true,
    "flashcardFlip": true,
    "reminderV2": true,
    "darkModeDefault": false
  },
  "defaults": {
    "quizQuestionCount": 10,
    "reminderTime": "19:00",
    "maxMaterials": 50
  },
  "content": {
    "welcomeMessage": "Siap belajar hari ini?",
    "bannerText": "Kuis Otomatis dari PDF!",
    "releaseNotes": "..."
  },
  "ui": {
    "primaryColor": "#7C3AED",
    "showBanner": true
  }
}
```

1. Ubah nilai yang diinginkan, misalnya `features.quizFromPdf` menjadi `false`.
2. **Naikkan `configVersion`** (misal `1` → `2`). Aplikasi hanya menerapkan
   config server yang `configVersion`-nya lebih besar dari yang tersimpan di
   perangkat (`SharedPreferences` key `remote_config`).
3. Tanpa restart server; perubahan dipakai saat APK dibuka berikutnya.
   Jika offline/server mati dalam 3 detik, aplikasi memakai config lokal
   terakhir dan tetap bisa dibuka.

Efek field: `features.quizFromPdf` menyembunyikan/menampilkan pintu masuk kuis
dari PDF (Dashboard, banner, tab Kuis, Upload Materi); `defaults.quizQuestionCount`
menjadi pilihan awal jumlah soal; `content.welcomeMessage` subjudul sapaan
Dashboard; `content.bannerText` judul banner kuis; `content.releaseNotes`
catatan rilis di dialog Tentang; `ui.primaryColor` warna primer tema;
`ui.showBanner` menampilkan/menyembunyikan banner kuis.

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
dari `version.json` + folder `apk/` (rilis 1.0.0 sudah tersedia). Alur startup
NoteKu sekarang tidak mengunduh/memaksa APK; gate pembaruan telah diganti
sinkronisasi config data maksimal 3 detik + pemeriksaan sesi login. Untuk
rilis APK baru, naikkan versi di `pubspec.yaml`, bangun APK, salin ke `apk/`,
lalu perbarui `version.json` (termasuk SHA-256 dan `fileSize`).
