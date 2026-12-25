import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/shared/models/reminder.dart';

void main() {
  group('ReminderSchedule', () {
    test('mengurai dan mengurutkan hari tanpa duplikat', () {
      expect(ReminderSchedule.weekdaysOf('5,1,3,3'), [1, 3, 5]);
      expect(ReminderSchedule.weekdaysOf(ReminderSchedule.daily), [1, 2, 3, 4, 5, 6, 7]);
      expect(ReminderSchedule.encodeWeekdays([5, 1, 3, 3]), '1,3,5');
    });

    test('label preset dikenali dengan benar', () {
      expect(ReminderSchedule.labelFor(ReminderSchedule.daily), 'Harian');
      expect(ReminderSchedule.labelFor('1,3,5'), 'Sen–Rab–Jum');
      expect(ReminderSchedule.labelFor('1,2,3,4,5'), 'Senin–Jumat');
      expect(ReminderSchedule.labelFor('6'), 'Sabtu');
      expect(ReminderSchedule.labelFor('6,7'), 'Akhir Pekan');
      expect(ReminderSchedule.labelFor('7'), 'Setiap Minggu');
      expect(ReminderSchedule.labelFor(''), 'Belum ada hari');
    });

    test('parseTime mengembalikan jam valid atau fallback 19:00', () {
      expect(ReminderSchedule.parseTime('07:45'), [7, 45]);
      expect(ReminderSchedule.parseTime('25:00'), [19, 0]);
      expect(ReminderSchedule.parseTime('bukan-jam'), [19, 0]);
      expect(ReminderSchedule.formatTime(7, 5), '07:05');
    });

    test('nextOccurrence harian memilih jadwal berikutnya', () {
      final from = DateTime(2026, 1, 5, 20, 0);
      final next = ReminderSchedule.nextOccurrence(
        ReminderSchedule.daily,
        '19:30',
        from: from,
      );

      expect(next, DateTime(2026, 1, 6, 19, 30));
    });

    test('nextOccurrence mingguan mencari hari yang dipilih', () {
      // 5 Januari 2026 adalah hari Senin.
      final monday = DateTime(2026, 1, 5, 10, 0);
      expect(monday.weekday, DateTime.monday);

      final next = ReminderSchedule.nextOccurrence('6', '08:00', from: monday);
      expect(next, DateTime(2026, 1, 10, 8, 0));
      expect(next!.weekday, DateTime.saturday);

      expect(
        ReminderSchedule.nextOccurrence('', '08:00', from: monday),
        isNull,
      );
    });
  });
}
