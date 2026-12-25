Folder ini berisi APK rilis yang sedang dilayani server pembaruan.

- `noteku-v1.0.0.apk` adalah APK rilis 1.0.0 (versionCode 1) hasil
  `flutter build apk --release`, sesuai dengan `../version.json`.
- Saat merilis versi baru, salin APK baru ke folder ini dengan nama yang sama
  seperti `apkUrl` di `../version.json` (misalnya `noteku-v1.1.0.apk`), lalu
  perbarui SHA-256 dan `fileSize` di manifest tersebut.
