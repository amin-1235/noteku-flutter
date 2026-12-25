# NoteKu

Aplikasi catatan kuliah **offline-first** berbasis Flutter (Dart ≥ 3.3, Material 3) dengan:

- Catatan per mata kuliah (CRUD, pencarian, filter, 3 catatan terbaru di dashboard).
- Upload materi PDF dan ekstraksi teks **di perangkat** memakai `syncfusion_flutter_pdf`.
- **Kuis otomatis dari PDF**: pilih 5, 10, atau 15 soal pilihan ganda (4 opsi), kerjakan dengan timer, lihat skor/pembahasan, dan riwayat hasil.
- Flashcard dengan mode review (balik kartu, tandai paham/belum paham).
- Pengingat belajar lokal (harian atau preset hari seperti `Sen–Rab–Jum`, `Sabtu`, akhir pekan) dengan `flutter_local_notifications` + `timezone`.
- Pengaturan: profil lokal, tema Terang/Gelap/Otomatis, notifikasi, bahasa, dan kunci aplikasi PIN 4 digit (hash SHA-256).
- **Update by data + login**: saat APK dibuka aplikasi sinkron `GET /v1/config` (maks 3 detik, aman offline), memeriksa token JWT di `flutter_secure_storage`, lalu menampilkan `MainShell` atau `LoginScreen`/`RegisterScreen`. UI (pesan sambutan, fitur kuis dari PDF, jumlah soal default, warna primer, banner) mengikuti config server tanpa membangun ulang APK.
- Akun & mode tamu: login/register ke API (`POST /v1/auth/login`, `POST /v1/auth/register`) atau masuk sebagai tamu offline; Settings → **Keluar** menghapus sesi dan kembali ke halaman login.

Semua data belajar (SQLite `noteku.db`, berkas PDF, preferensi) tetap tersimpan lokal di perangkat. Backend hanya dipakai untuk konfigurasi data dan autentikasi.

---

## Struktur Proyek

```
noteku/
├── lib/
│   ├── main.dart                     # bootstrap: DB, prefs, notifikasi, ProviderScope
│   ├── app.dart                      # NoteKuApp (tema dari config), app-lock, MainShell 5 tab
│   ├── core/
│   │   ├── config/remote_config_service.dart   # GET /v1/config (maks 3 dtk), model & cache remote_config
│   │   ├── config/remote_config_provider.dart  # state RemoteConfig + refresh()
│   │   ├── constants/app_colors.dart
│   │   ├── theme/app_theme.dart          # tema light/dark + primaryColor dari config
│   │   ├── database/database_helper.dart # skema 9 tabel, FK, seed data
│   │   ├── notifications/notification_service.dart
│   │   ├── updater/update_gate.dart      # splash → sync config + cek token → MainShell/Login
│   │   ├── updater/update_service.dart   # manifest /v1/version & info versi (About)
│   │   ├── utils/date_formatter.dart
│   │   └── widgets/{stat_card,quick_access_card,note_tile,noteku_logo}.dart
│   ├── features/
│   │   ├── auth/{data, presentation}/    # AuthService, AuthProvider, LoginScreen, RegisterScreen
│   │   ├── dashboard/presentation/dashboard_screen.dart
│   │   ├── notes/{data,presentation}/...
│   │   ├── courses/{data,presentation}/...
│   │   ├── materials/{data,presentation}/...
│   │   ├── flashcards/{data,presentation}/...
│   │   ├── quiz/{data,domain,presentation}/...
│   │   ├── reminders/{data,presentation}/...
│   │   └── settings/presentation/{settings_screen,profile_edit_screen,security_screen}.dart
│   └── shared/
│       ├── models/{note,course,material,flashcard,quiz,reminder}.dart
│       └── providers/app_providers.dart
├── test/
│   ├── widget_test.dart
│   ├── quiz_generator_test.dart
│   ├── schedule_update_test.dart
│   ├── reminder_schedule_test.dart
│   ├── update_info_test.dart
│   ├── auth_service_test.dart        # validasi JWT & pesan offline/error API
│   ├── remote_config_test.dart       # parsing/fetch/cache config
│   └── auth_flow_test.dart           # UpdateGate ↔ Login/Register/guest/logout
├── server/
│   ├── server.js                     # API gabungan (config, auth, version, APK) tanpa deps npm
│   ├── vendor/bcrypt.js              # bcryptjs di-vendor
│   ├── version.json + apk/           # manifest & APK rilis 1.0.0
│   ├── api/
│   │   ├── server.js + package.json  # entrypoint API mandiri (npm bcryptjs)
│   │   ├── README.md
│   │   └── data/{config.json,users.json,version.json}  # seed ain@noteku.com / password123
│   └── README.md
├── android/                          # manifest izin, network_security_config, FileProvider
└── ../ulak_updater/                  # paket lokal installer APK (dipakai UpdateService)
```

## Skema SQLite

Tabel: `User`, `Course`, `Note`, `Material`, `Flashcard`, `Quiz`, `QuizQuestion`, `QuizResult`, `Reminder` dengan foreign key dan indeks. Data awal:

- User: **Ain** (`ain@gmail.com`, avatar `A`).
- Enam mata kuliah contoh (berbagai warna).
- Tiga catatan contoh.

`DatabaseHelper._onUpgrade` sudah disiapkan untuk migrasi versi skema berikutnya.

---

## Prasyarat

- Flutter SDK stabil dengan Dart ≥ 3.3 (proyek ini diuji dengan Flutter 3.47 / Dart 3.13).
- Android SDK (platform & build-tools terbaru yang didukung Flutter) dan JDK 17/21.
- Node.js ≥ 18 hanya jika ingin menjalankan server pembaruan.
- Folder paket lokal `ulak_updater` harus berada satu tingkat di atas proyek ini:
  ```
  /path/ke/parent/
  ├── ulak_updater/
  └── noteku/
  ```

## Menjalankan & Build

```bash
# di dalam folder noteku/
flutter pub get

# cek kualitas kode & jalankan unit/widget test
flutter analyze
flutter test

# terminal lain: jalankan API lokal (port 3000, tanpa dependensi npm)
cd server && node server.js

# kembali ke root proyek: jalankan ke emulator Android (default http://10.0.2.2:3000)
cd ..
flutter run

# build APK rilis dengan API produksi (HTTPS)
flutter build apk --release \
  --dart-define=API_BASE_URL=https://api.noteku.com

# perangkat fisik SATU JARINGAN Wi-Fi dengan komputer server (tanpa kabel USB)
flutter run --dart-define=API_BASE_URL=http://192.168.1.2:3000

# perangkat fisik + server lokal via adb reverse
# (HANYA berfungsi selama kabel USB masih terpasang)
adb reverse tcp:3000 tcp:3000
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

> **Penting untuk perangkat fisik:** `10.0.2.2` hanya alias host di emulator
> Android, sedangkan `127.0.0.1` + `adb reverse` hanya berfungsi selama kabel
> USB terpasang. Jika USB dilepas, ponsel tidak bisa mencapai server lewat
> alamat itu meskipun kuota internet aktif (muncul pesan
> `Tidak dapat terhubung ke server. Periksa kuota internet.`). Untuk perangkat
> fisik yang berdiri sendiri, bangun APK dengan `API_BASE_URL` yang bisa
> dijangkau ponsel: IP LAN komputer (jika ponsel tersambung ke Wi-Fi yang sama)
> atau URL HTTPS publik (deploy ke VPS/domain, atau sementara lewat Cloudflare
> Tunnel/ngrok):
> ```bash
> # contoh sementara: teruskan server lokal port 3000 ke URL HTTPS publik
> cloudflared tunnel --url http://127.0.0.1:3000
> flutter build apk --release \
>   --dart-define=API_BASE_URL=https://<subdomain>.trycloudflare.com
> ```
> URL tunnel cepat bersifat sementara; untuk produksi gunakan domain HTTPS tetap.

Hasil APK rilis:

```
build/app/outputs/flutter-apk/app-release.apk
```

> Catatan lingkungan: bila Java sistem bukan JDK 17/21, set `JAVA_HOME` dan
> `ANDROID_HOME` sebelum memanggil perintah Flutter/Gradle. Contoh di mesin
> pengembangan ini:
> ```bash
> export ANDROID_HOME=$HOME/android-sdk
> export JAVA_HOME=$HOME/jdk/jdk-21.0.12.1
> export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$PATH"
> ```

### Konfigurasi Android

- `AndroidManifest.xml`: `INTERNET`, `ACCESS_NETWORK_STATE`, `REQUEST_INSTALL_PACKAGES`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, label **NoteKu**, `networkSecurityConfig="@xml/network_security_config"`, FileProvider `${applicationId}.ulakprovider` → `@xml/ulak_file_paths`, receiver notifikasi lokal, dan `<queries>` untuk package installer. Untuk pengembangan lokal, `network_security_config.xml` mengizinkan cleartext HTTP (default `http://10.0.2.2:3000`); setel `cleartextTrafficPermitted="false"` dan `usesCleartextTraffic="false"` saat produksi sudah HTTPS.
- `android/app/build.gradle.kts`: desugaring `desugar_jdk_libs:2.1.4` untuk `flutter_local_notifications`, Java 17, `versionCode`/`versionName` mengikuti `pubspec.yaml` (`version: 1.0.0+1`).
- Rilis bawaan ditandatangani dengan debug key agar `flutter build apk --release` langsung berjalan; ganti `signingConfig` dengan keystore rilis Anda sebelum distribusi nyata.

---

## Update by Data & Login

### Alur saat APK dibuka

1. `main.dart` menyiapkan format tanggal Indonesia, SQLite, `SharedPreferences`, dan notifikasi pengingat lokal (gagal init notifikasi tidak memblokir startup). `UlakUpdater.init` tidak lagi dipanggil.
2. `NoteKuApp` membungkus `UpdateGate(child: MainShell())` dan membaca `remoteConfigProvider` untuk `ui.primaryColor` tema.
3. Setelah frame pertama, `UpdateGate` menampilkan splash NoteKu lalu menjalankan:
   - **Sinkron config** `GET {API_BASE_URL}/v1/config` dengan batas total **3 detik** (timeout + cek konektivitas). Offline, server mati, HTTP error, JSON rusak, atau timeout hanya dicatat via `debugPrint`; aplikasi memakai config lokal terakhir (`SharedPreferences` key `remote_config`) atau default.
   - Config server hanya disimpan/diterapkan bila `configVersion`-nya **lebih besar** dari config lokal.
   - **Cek sesi** `AuthService.isLoggedIn()` membaca token JWT dari `flutter_secure_storage` dan memverifikasi klaim `exp` tanpa jaringan (dibatasi 2 detik).
4. Bila token valid → `MainShell` (5 tab). Bila tidak ada/kedaluwarsa → `LoginScreen`.
5. `LoginScreen` → `POST /v1/auth/login`; tautan **Belum punya akun? Daftar** membuka `RegisterScreen` → `POST /v1/auth/register` (auto-login lalu kembali ke root). Sukses mengubah state auth sehingga `UpdateGate` otomatis mengganti layar; tidak ada `pushReplacement` manual ke `MainShell`.
6. Tombol **Masuk sebagai Tamu (Offline)** membuka dashboard tanpa token (sesi tamu tidak disimpan).
7. Settings → **Keluar** menghapus token + user dari secure storage dan mengembalikan `UpdateGate` ke `LoginScreen`.
8. Error jaringan pada login/register memakai pesan persis: `Tidak dapat terhubung ke server. Periksa kuota internet.` (timeout request 10 detik). Error dari server (misal `Email atau password salah.`) tampil inline dari `authProvider.state.error`.

Base URL API diatur saat kompilasi lewat `String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000')`.

### Respons UI terhadap config server

| Field config | Efek di aplikasi |
| --- | --- |
| `features.quizFromPdf` | Menyembunyikan/menampilkan akses kuis dari PDF: kartu "Mulai Kuis" & banner di Dashboard, tab Kuis, upload materi (`Simpan & Buat Kuis`). Kuis tersimpan tetap bisa dikerjakan. |
| `defaults.quizQuestionCount` | Pilihan awal jumlah soal di layar setup kuis. |
| `content.welcomeMessage` | Subjudul sapaan di Dashboard. |
| `content.bannerText` | Judul banner kuis di Dashboard/tab Kuis. |
| `content.releaseNotes` | Catatan rilis di dialog Tentang (Settings). |
| `ui.primaryColor` | Warna primer tema aplikasi (`AppTheme.lightWithPrimary` / `darkWithPrimary`). |
| `ui.showBanner` | Menampilkan/menyembunyikan banner kuis. |
| `features.flashcardFlip`, `reminderV2`, `darkModeDefault`, `defaults.reminderTime`, `defaults.maxMaterials` | Tersedia di model `RemoteConfig` untuk pengembangan fitur berikutnya. |

### Server API

`server/server.js` adalah server Node.js tanpa dependensi npm (bcryptjs di
`server/vendor/bcrypt.js`) yang melayani API sekaligus manifest/APK:

| Metode | Endpoint | Keterangan |
| --- | --- | --- |
| `GET` | `/v1/config` | Membaca ulang `server/api/data/config.json` setiap request (langsung aktif tanpa restart). |
| `POST` | `/v1/auth/login` | `{email,password}` → `200 {token,user}` atau `401 {message}`. |
| `POST` | `/v1/auth/register` | `{nama,email,password}` → `200 {token,user}` (auto-login) atau `409` bila email terdaftar. |
| `GET` | `/v1/health` | `{status:"ok"}`. |
| `GET` | `/v1/version`, `/apk/<file>.apk` | Manifest & unduhan APK rilis yang masih dipertahankan. |

Password memakai hash bcrypt dan token berupa JWT HS256 (`exp` default 30 hari).
Akun seed: `ain@noteku.com` / `password123` di `server/api/data/users.json`.
Jalankan lokal dengan `cd server && node server.js` (port 3000, atur `PORT` /
`JWT_SECRET` lewat environment). Ada juga entrypoint API mandiri
`server/api/server.js` (npm `bcryptjs`) yang membaca folder data yang sama.

Deploy ke `/var/www/noteku` (perlu hak admin; `sudo` tanpa password tidak
tersedia di lingkungan ini):

```bash
sudo mkdir -p /var/www/noteku
sudo cp -r server/. /var/www/noteku/
sudo rm -rf /var/www/noteku/node_modules /var/www/noteku/api/node_modules
sudo chown -R www-data:www-data /var/www/noteku
```

Config server yang dipakai aplikasi diedit di
`/var/www/noteku/api/data/config.json`. Setiap perubahan config **wajib
menaikkan `configVersion`** agar diterapkan aplikasi, misalnya ubah
`features.quizFromPdf` menjadi `false` dan `configVersion` dari `1` ke `2`.
Detail endpoint, systemd, dan produksi HTTPS ada di `server/README.md` dan
`server/api/README.md`.

### Catatan `UpdateService` / APK updater

`lib/core/updater/update_service.dart` dan paket lokal `ulak_updater` tetap ada
untuk info versi di dialog Tentang dan kontrak `GET /v1/version`; namun alur
startup sekarang **tidak mengunduh APK dan tidak menampilkan dialog update
paksa**. Pembaruan aplikasi dilakukan dengan mengubah data di server
(`config.json`) atau merilis APK baru secara manual.

---

## Fitur Utama Lainnya

- **Kuis dari PDF**: `file_picker` memilih PDF → `QuizGenerator.extractPdfText` mengekstrak teks di perangkat → `QuizGenerator.generate(count: 5|10|15)` membuat soal cloze 4 opsi → disimpan ke tabel `Quiz` + `QuizQuestion` → hasil (`skor`, `benar`, `salah`, `durasi_detik`) disimpan ke `QuizResult`. Materi di bawah 200 karakter menghasilkan pesan yang mengandung **“Materi terlalu pendek”**.
- **Pengingat**: `ReminderNotificationService` menginisialisasi zona `Asia/Jakarta`, meminta izin notifikasi Android 13+, dan menjadwalkan ulang pengingat aktif saat aplikasi dibuka atau saat toggle notifikasi diaktifkan. Menonaktifkan notifikasi membatalkan semua jadwal.
- **Tema**: ungu utama `#7C3AED`, pastel `#F5F3FF`/`#EDE9FE`, aksen kuning `#FBBF24`, hijau `#10B981`, biru `#3B82F6`, pink `#EC4899`; mendukung Terang, Gelap, dan Otomatis.
- **Keamanan**: PIN 4 digit disimpan sebagai hash SHA-256 di `SharedPreferences`; layar kunci muncul saat aplikasi kembali dari latar belakang.

## Pengujian

```bash
flutter analyze   # harus: No issues found!
flutter test      # unit test generator kuis, jadwal pengingat, manifest update, widget
```
