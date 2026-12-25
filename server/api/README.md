# NoteKu API Server (entrypoint mandiri)

API Node.js untuk kebutuhan **auto update by data + login** NoteKu. Semua data
disimpan sebagai berkas JSON sehingga bisa diubah di server tanpa membangun
ulang APK.

> Server gabungan yang juga melayani `/v1/version` dan `/apk/*` tanpa dependensi
> npm ada di `../server.js` dan membaca berkas data yang sama di folder
> `data/` ini. Lihat `../README.md` untuk deploy ke `/var/www/noteku`.

## Endpoint

| Metode | Path | Body | Respons sukses |
| --- | --- | --- | --- |
| `POST` | `/v1/auth/login` | `{"email":"...","password":"..."}` | `200 {"token":"...","user":{"id","nama","email"}}` |
| `POST` | `/v1/auth/register` | `{"nama":"...","email":"...","password":"..."}` | `200 {"token":"...","user":{"id","nama","email"}}` |
| `GET` | `/v1/config` | – | `200` isi `data/config.json` |
| `GET` | `/v1/version` | – | `200` isi `data/version.json` (opsional) |
| `GET` | `/v1/health` | – | `200 {"status":"ok"}` |

- Password di-hash dengan **bcrypt** (`bcryptjs`, 10 rounds).
- Token berupa **JWT HS256** (`node:crypto`) berisi `sub`, `nama`, `email`,
  `iat`, dan `exp` (7 hari). Aplikasi Flutter memeriksa klaim `exp` sebelum
  menganggap sesi masih berlaku.
- Respons error memakai `{"message":"..."}` dan pesan berbahasa Indonesia,
  misalnya `401 Email atau password salah.`, `409 Email sudah terdaftar.
  Silakan masuk.`, atau `400 Password minimal 6 karakter.`.
- `GET /v1/config` membaca ulang `data/config.json` pada setiap permintaan,
  jadi perubahan konfigurasi langsung dilayani tanpa restart.
- CORS terbuka (`*`) dan preflight `OPTIONS` didukung.

## Akun seed

`data/users.json` sudah berisi satu akun contoh (password tersimpan sebagai
hash bcrypt):

| Nama | Email | Password |
| --- | --- | --- |
| Ain | `ain@noteku.com` | `password123` |

> Ganti password/akun ini sebelum dipakai di produksi. Pendaftaran baru lewat
> `POST /v1/auth/register` akan menambahkan pengguna ke `data/users.json`.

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
| `NOTEKU_DATA_DIR` | `./data` | Lokasi `config.json`, `users.json`, `version.json` |

Contoh:

```bash
JWT_SECRET="$(openssl rand -hex 32)" PORT=3000 npm start
```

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

## Konfigurasi data (`data/config.json`)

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

Efek di aplikasi:

- `features.quizFromPdf`: menampilkan/menyembunyikan pintu masuk kuis dari PDF
  (akses cepat Dashboard, banner kuis, tab Kuis, Upload Materi). Kuis yang
  sudah tersimpan tetap dapat dikerjakan.
- `defaults.quizQuestionCount`: pilihan awal jumlah soal di layar setup kuis.
- `content.welcomeMessage`: subjudul sapaan di Dashboard.
- `content.bannerText`: judul banner kuis di Dashboard/tab Kuis.
- `content.releaseNotes`: catatan rilis di dialog Tentang.
- `ui.primaryColor`: warna primer tema aplikasi.
- `ui.showBanner`: menampilkan/menyembunyikan banner kuis.

Cara mengubah konfigurasi **tanpa membangun ulang APK**:

1. Edit `data/config.json` (di deployment: `/var/www/noteku/api/data/config.json`).
2. **Naikkan `configVersion`** (misalnya `1` → `2`). Aplikasi hanya menerapkan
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
