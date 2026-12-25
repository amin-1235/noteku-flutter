import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/core/updater/update_service.dart';
import 'package:noteku_app/core/utils/date_formatter.dart';
import 'package:noteku_app/shared/models/reminder.dart';

void main() {
  group('ReminderSchedule', () {
    test('preset dan label jadwal', () {
      expect(ReminderSchedule.presets['Harian'], ReminderSchedule.daily);
      expect(ReminderSchedule.presets['Sen–Rab–Jum'], '1,3,5');
      expect(ReminderSchedule.presets['Sabtu'], '6');

      expect(ReminderSchedule.labelFor(ReminderSchedule.daily), 'Harian');
      expect(ReminderSchedule.labelFor('1,3,5'), 'Sen–Rab–Jum');
      expect(ReminderSchedule.labelFor('1,2,3,4,5,6,7'), 'Harian');
      expect(ReminderSchedule.labelFor('6,7'), 'Akhir Pekan');
      expect(ReminderSchedule.labelFor('7'), 'Setiap Minggu');
      expect(ReminderSchedule.labelFor('2,4'), 'Selasa, Kamis');
      expect(ReminderSchedule.labelFor(''), 'Belum ada hari');
    });

    test('encodeWeekdays mengurutkan dan menghapus duplikat', () {
      expect(ReminderSchedule.encodeWeekdays([5, 1, 3, 3, 9]), '1,3,5');
      expect(ReminderSchedule.weekdaysOf('1,3,5'), [1, 3, 5]);
      expect(
        ReminderSchedule.weekdaysOf(ReminderSchedule.daily),
        [1, 2, 3, 4, 5, 6, 7],
      );
      expect(ReminderSchedule.weekdaysOf('tidak valid'), isEmpty);
    });

    test('parseTime dan formatTime', () {
      expect(ReminderSchedule.parseTime('19:30'), [19, 30]);
      expect(ReminderSchedule.parseTime('07:05'), [7, 5]);
      expect(ReminderSchedule.parseTime('salah'), [19, 0]);
      expect(ReminderSchedule.parseTime('25:99'), [19, 0]);
      expect(ReminderSchedule.formatTime(7, 5), '07:05');
      expect(ReminderSchedule.formatTime(19, 30), '19:30');
    });

    test('nextOccurrence menghitung jadwal harian berikutnya', () {
      // Kamis, 24 Desember 2026 pukul 10.00.
      final now = DateTime(2026, 12, 24, 10, 0);
      expect(now.weekday, DateTime.thursday);

      final besok = ReminderSchedule.nextOccurrence(
        ReminderSchedule.daily,
        '09:00',
        from: now,
      );
      expect(besok, DateTime(2026, 12, 25, 9, 0));

      final nanti = ReminderSchedule.nextOccurrence(
        ReminderSchedule.daily,
        '19:00',
        from: now,
      );
      expect(nanti, DateTime(2026, 12, 24, 19, 0));
    });

    test('nextOccurrence memilih hari yang dipilih saja', () {
      final now = DateTime(2026, 12, 24, 10, 0); // Kamis

      expect(
        ReminderSchedule.nextOccurrence('1,3,5', '19:00', from: now),
        DateTime(2026, 12, 25, 19, 0), // Jumat
      );
      expect(
        ReminderSchedule.nextOccurrence('6', '08:15', from: now),
        DateTime(2026, 12, 26, 8, 15), // Sabtu
      );
      expect(
        ReminderSchedule.nextOccurrence('7', '08:15', from: now),
        DateTime(2026, 12, 27, 8, 15), // Minggu
      );
      expect(
        ReminderSchedule.nextOccurrence('4', '19:00', from: now),
        DateTime(2026, 12, 24, 19, 0), // Kamis malam ini
      );
      expect(
        ReminderSchedule.nextOccurrence('4', '09:00', from: now),
        DateTime(2026, 12, 31, 9, 0), // Kamis berikutnya
      );
      expect(ReminderSchedule.nextOccurrence('', '19:00', from: now), isNull);
    });
  });

  group('DateFormatter', () {
    setUpAll(() async {
      await DateFormatter.init();
    });

    test('formatClock mm:ss dan jam', () {
      expect(DateFormatter.formatClock(0), '00:00');
      expect(DateFormatter.formatClock(65), '01:05');
      expect(DateFormatter.formatClock(3661), '1:01:01');
      expect(DateFormatter.formatClock(-5), '00:00');
    });

    test('formatDuration dan formatBytes', () {
      expect(DateFormatter.formatDuration(45), '45 detik');
      expect(DateFormatter.formatDuration(120), '2 menit');
      expect(DateFormatter.formatDuration(3600), '1 jam');
      expect(DateFormatter.formatBytes(0), '0 B');
      expect(DateFormatter.formatBytes(2048), '2.0 KB');
      expect(DateFormatter.formatBytes(5 * 1024 * 1024), '5.0 MB');
    });
  });

  group('UpdateInfo', () {
    Map<String, dynamic> validJson() => {
          'versionCode': 2,
          'versionName': '1.0.1',
          'apkUrl': '/apk/noteku-v1.0.1.apk',
          'sha256': 'A' * 64,
          'releaseNotes': 'Perbaikan bug',
          'forceUpdate': false,
          'fileSize': 12345678,
        };

    test('membaca manifest dengan benar', () {
      final info = UpdateInfo.fromJson(validJson());
      expect(info.versionCode, 2);
      expect(info.versionName, '1.0.1');
      expect(info.apkUrl, '/apk/noteku-v1.0.1.apk');
      expect(info.sha256, 'a' * 64);
      expect(info.releaseNotes, 'Perbaikan bug');
      expect(info.forceUpdate, isFalse);
      expect(info.fileSize, 12345678);
    });

    test('field opsional memakai default', () {
      final json = validJson()
        ..remove('forceUpdate')
        ..remove('fileSize')
        ..remove('releaseNotes');
      final info = UpdateInfo.fromJson(json);
      expect(info.forceUpdate, isFalse);
      expect(info.fileSize, 0);
      expect(info.releaseNotes, '');
    });

    test('menolak sha256 tidak valid dan versionCode kosong', () {
      expect(
        () => UpdateInfo.fromJson(validJson()..['sha256'] = 'abc'),
        throwsFormatException,
      );
      expect(
        () => UpdateInfo.fromJson(validJson()..['versionCode'] = 0),
        throwsFormatException,
      );
      expect(
        () => UpdateInfo.fromJson(validJson()..['apkUrl'] = ''),
        throwsFormatException,
      );
    });
  });

  group('UpdateService.resolveApkUri', () {
    final base = Uri.parse('https://updates.noteku.com');

    test('menerima URL relatif dan absolut dari host yang sama', () {
      expect(
        UpdateService.resolveApkUri(base, '/apk/noteku-v1.0.1.apk').toString(),
        'https://updates.noteku.com/apk/noteku-v1.0.1.apk',
      );
      expect(
        UpdateService.resolveApkUri(
          base,
          'https://updates.noteku.com/apk/noteku-v1.0.1.apk',
        ).toString(),
        'https://updates.noteku.com/apk/noteku-v1.0.1.apk',
      );
    });

    test('menolak HTTP, host lain, dan port lain', () {
      expect(
        () => UpdateService.resolveApkUri(base, 'http://updates.noteku.com/a.apk'),
        throwsA(isA<UpdateException>()),
      );
      expect(
        () => UpdateService.resolveApkUri(base, 'https://evil.example/a.apk'),
        throwsA(isA<UpdateException>()),
      );
      expect(
        () => UpdateService.resolveApkUri(base, 'https://updates.noteku.com:8443/a.apk'),
        throwsA(isA<UpdateException>()),
      );
      expect(
        () => UpdateService.resolveApkUri(base, '   '),
        throwsA(isA<UpdateException>()),
      );
    });
  });
}
