Folder ini berisi APK rilis yang dilayani server pembaruan.

- `version.json` rilis 1.2.0 (`versionCode` 2) menunjuk ke
  `noteku-v1.2.0.apk`. Bangun APK dengan `flutter build apk --release`
  (lihat README utama), salin ke folder ini dengan nama tersebut, lalu
  perbarui `sha256` dan `fileSize` di `../version.json` dan
  `../api/data/version.json` sesuai berkas APK yang baru.
- `noteku-v1.0.0.apk` adalah APK rilis lama (versionCode 1) yang masih
  disimpan sebagai arsip.
- Saat merilis versi baru berikutnya, naikkan `version` di `pubspec.yaml`,
  salin APK dengan nama sesuai `apkUrl`, lalu perbarui manifest tersebut.
