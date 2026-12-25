import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:sqflite/sqflite.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/database/database_helper.dart';
import '../../../shared/models/reminder.dart';

/// SQLite access for the `Reminder` table.
class ReminderDao {
  ReminderDao({DatabaseHelper? helper})
      : _helper = helper ?? DatabaseHelper.instance;

  final DatabaseHelper _helper;

  static const String _baseSelect = '''
    SELECT r.id, r.title, r.course_id, r.jadwal, r.jam, r.aktif, r.next_at,
           c.nama AS course_name, c.warna AS course_color
    FROM Reminder r
    LEFT JOIN Course c ON c.id = r.course_id
  ''';

  Future<List<Reminder>> getAll() async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect ORDER BY r.aktif DESC, r.id DESC',
    );
    return rows.map(Reminder.fromMap).toList();
  }

  Future<List<Reminder>> getActive() async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect WHERE r.aktif = 1 ORDER BY r.id ASC',
    );
    return rows.map(Reminder.fromMap).toList();
  }

  Future<Reminder?> getById(int id) async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      '$_baseSelect WHERE r.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return Reminder.fromMap(rows.first);
  }

  Future<int> insert(Reminder reminder) async {
    final db = await _helper.database;
    final map = reminder.toMap()..remove('id');
    return db.insert('Reminder', map);
  }

  Future<int> update(Reminder reminder) async {
    final db = await _helper.database;
    final id = reminder.id;
    if (id == null) {
      throw ArgumentError('Reminder.id wajib ada untuk update');
    }
    return db.update(
      'Reminder',
      {
        'title': reminder.title,
        'course_id': reminder.courseId,
        'jadwal': reminder.jadwal,
        'jam': reminder.jam,
        'aktif': reminder.aktif ? 1 : 0,
        'next_at': reminder.nextAt?.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> delete(int id) async {
    final db = await _helper.database;
    return db.delete('Reminder', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> countActive() async {
    final db = await _helper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM Reminder WHERE aktif = 1',
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }
}

/// Schedules, cancels and reschedules local notifications for reminders.
///
/// Uses the `Asia/Jakarta` timezone (WIB) so schedules stay predictable for
/// Indonesian students. All methods are safe to call from UI code; failures
/// are logged instead of crashing the app.
class ReminderNotificationService {
  ReminderNotificationService._();

  static final ReminderNotificationService instance =
      ReminderNotificationService._();

  static const String _channelId = 'noteku_reminders';
  static const String _channelName = 'Pengingat Belajar';
  static const String _channelDescription =
      'Notifikasi jadwal belajar yang dibuat di NoteKu';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
  );

  /// Initializes the plugin and timezone database. Idempotent.
  Future<void> init() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);
    _initialized = true;
  }

  /// Requests Android 13+ notification permission. Returns true when granted
  /// (or when the platform has no runtime permission).
  Future<bool> requestPermission() async {
    try {
      await init();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return true;
      final granted = await android.requestNotificationsPermission();
      return granted ?? true;
    } catch (error) {
      debugPrint('ReminderNotificationService.requestPermission: $error');
      return false;
    }
  }

  /// Cancels every scheduled notification and re-schedules all active rows.
  /// Called when the app opens and when notifications are re-enabled.
  Future<void> rescheduleAll(List<Reminder> reminders) async {
    try {
      await init();
      await _plugin.cancelAll();
      for (final reminder in reminders.where((r) => r.aktif && r.id != null)) {
        try {
          await _scheduleOne(reminder);
        } catch (error) {
          debugPrint(
            'ReminderNotificationService: gagal menjadwalkan #${reminder.id}: $error',
          );
        }
      }
    } catch (error) {
      debugPrint('ReminderNotificationService.rescheduleAll: $error');
    }
  }

  /// Replaces the scheduled notifications for one reminder.
  Future<void> syncReminder(Reminder reminder) async {
    try {
      await init();
      final id = reminder.id;
      if (id == null) return;
      await _cancelIds(id);
      if (reminder.aktif) await _scheduleOne(reminder);
    } catch (error) {
      debugPrint('ReminderNotificationService.syncReminder: $error');
    }
  }

  /// Cancels notifications that belong to [reminderId].
  Future<void> cancelReminder(int reminderId) async {
    try {
      await init();
      await _cancelIds(reminderId);
    } catch (error) {
      debugPrint('ReminderNotificationService.cancelReminder: $error');
    }
  }

  /// Cancels all NoteKu notifications.
  Future<void> cancelAll() async {
    try {
      await init();
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('ReminderNotificationService.cancelAll: $error');
    }
  }

  Future<void> _cancelIds(int reminderId) async {
    for (var slot = 0; slot <= 7; slot++) {
      await _plugin.cancel(reminderId * 10 + slot);
    }
  }

  Future<void> _scheduleOne(Reminder reminder) async {
    final id = reminder.id;
    if (id == null || reminder.weekdays.isEmpty) return;

    final time = ReminderSchedule.parseTime(reminder.jam);
    final hour = time[0];
    final minute = time[1];
    final now = tz.TZDateTime.now(tz.local);
    final course =
        reminder.courseName == null ? '' : ' (${reminder.courseName})';
    final body = 'Jangan lupa belajar: ${reminder.title}$course. Semangat! 💪';
    final payload = 'reminder:$id';

    if (reminder.isDaily) {
      var next = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        hour,
        minute,
      );
      if (!next.isAfter(now)) {
        next = next.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        id * 10,
        'Pengingat Belajar',
        body,
        next,
        _details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: payload,
      );
      return;
    }

    for (final weekday in reminder.weekdays) {
      final diff = (weekday - now.weekday + 7) % 7;
      var next = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + diff,
        hour,
        minute,
      );
      if (!next.isAfter(now)) {
        next = next.add(const Duration(days: 7));
      }
      await _plugin.zonedSchedule(
        id * 10 + weekday,
        'Pengingat Belajar',
        body,
        next,
        _details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: payload,
      );
    }
  }
}
