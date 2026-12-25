import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/core/updater/update_service.dart';

const String _validSha =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

Map<String, dynamic> _validJson() => {
      'versionCode': 2,
      'versionName': '1.1.0',
      'apkUrl': '/apk/noteku-1.1.0.apk',
      'sha256': _validSha.toUpperCase(),
      'releaseNotes': 'Perbaikan bug dan kuis PDF.',
      'forceUpdate': false,
      'fileSize': 12345678,
    };

void main() {
  group('UpdateInfo.fromJson', () {
    test('mengurai manifest versi yang valid', () {
      final info = UpdateInfo.fromJson(_validJson());

      expect(info.versionCode, 2);
      expect(info.versionName, '1.1.0');
      expect(info.apkUrl, '/apk/noteku-1.1.0.apk');
      expect(info.normalizedSha256, _validSha);
      expect(info.releaseNotes, 'Perbaikan bug dan kuis PDF.');
      expect(info.forceUpdate, isFalse);
      expect(info.fileSize, 12345678);
    });

    test('menolak sha256 yang tidak valid', () {
      final json = _validJson()..['sha256'] = 'abc123';
      expect(() => UpdateInfo.fromJson(json), throwsFormatException);
    });

    test('menolak versionCode tidak positif', () {
      final json = _validJson()..['versionCode'] = 0;
      expect(() => UpdateInfo.fromJson(json), throwsFormatException);
    });
  });

  group('UpdateService.resolveApkUri', () {
    final base = Uri.parse('https://updates.noteku.com');

    test('mengizinkan URL HTTPS relatif dan absolut di host yang sama', () {
      expect(
        UpdateService.resolveApkUri(base, '/apk/noteku.apk').toString(),
        'https://updates.noteku.com/apk/noteku.apk',
      );
      expect(
        UpdateService.resolveApkUri(
          base,
          'https://updates.noteku.com/apk/noteku.apk',
        ).toString(),
        'https://updates.noteku.com/apk/noteku.apk',
      );
    });

    test('menolak HTTP dan host yang berbeda', () {
      expect(
        () => UpdateService.resolveApkUri(base, 'http://updates.noteku.com/a.apk'),
        throwsA(isA<UpdateException>()),
      );
      expect(
        () => UpdateService.resolveApkUri(base, 'https://evil.example/a.apk'),
        throwsA(isA<UpdateException>()),
      );
    });
  });
}
