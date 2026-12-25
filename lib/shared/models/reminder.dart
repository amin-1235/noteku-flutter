/// A study reminder. `jadwal` is either `daily` or a CSV of ISO weekdays
/// (1 = Senin … 7 = Minggu); `jam` is `HH:mm`.
class Reminder {
  const Reminder({
    this.id,
    required this.title,
    this.courseId,
    required this.jadwal,
    required this.jam,
    this.aktif = true,
    this.nextAt,
    this.courseName,
    this.courseColor,
  });

  final int? id;
  final String title;
  final int? courseId;
  final String jadwal;
  final String jam;
  final bool aktif;
  final DateTime? nextAt;
  final String? courseName;
  final String? courseColor;

  bool get isDaily => jadwal == ReminderSchedule.daily;
  List<int> get weekdays => ReminderSchedule.weekdaysOf(jadwal);

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'course_id': courseId,
      'jadwal': jadwal,
      'jam': jam,
      'aktif': aktif ? 1 : 0,
      'next_at': nextAt?.toIso8601String(),
    };
  }

  factory Reminder.fromMap(Map<String, Object?> map) {
    return Reminder(
      id: (map['id'] as num?)?.toInt(),
      title: map['title'] as String? ?? '',
      courseId: (map['course_id'] as num?)?.toInt(),
      jadwal: map['jadwal'] as String? ?? ReminderSchedule.daily,
      jam: map['jam'] as String? ?? '19:00',
      aktif: ((map['aktif'] as num?)?.toInt() ?? 1) == 1,
      nextAt: DateTime.tryParse(map['next_at'] as String? ?? ''),
      courseName: map['course_name'] as String?,
      courseColor: map['course_color'] as String?,
    );
  }

  Reminder copyWith({
    int? id,
    String? title,
    int? courseId,
    bool clearCourse = false,
    String? jadwal,
    String? jam,
    bool? aktif,
    DateTime? nextAt,
    bool clearNextAt = false,
    String? courseName,
    String? courseColor,
  }) {
    return Reminder(
      id: id ?? this.id,
      title: title ?? this.title,
      courseId: clearCourse ? null : (courseId ?? this.courseId),
      jadwal: jadwal ?? this.jadwal,
      jam: jam ?? this.jam,
      aktif: aktif ?? this.aktif,
      nextAt: clearNextAt ? null : (nextAt ?? this.nextAt),
      courseName: clearCourse ? null : (courseName ?? this.courseName),
      courseColor: clearCourse ? null : (courseColor ?? this.courseColor),
    );
  }
}

/// Helpers for reminder schedules shared by UI, DAO and notifications.
class ReminderSchedule {
  ReminderSchedule._();

  static const String daily = 'daily';

  static const List<String> dayNames = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  /// Preset label → stored `jadwal` value.
  static const Map<String, String> presets = {
    'Harian': daily,
    'Sen–Rab–Jum': '1,3,5',
    'Senin–Jumat': '1,2,3,4,5',
    'Sabtu': '6',
    'Akhir Pekan': '6,7',
  };

  static String nameOfDay(int weekday) {
    if (weekday < 1 || weekday > 7) return '';
    return dayNames[weekday - 1];
  }

  static List<int> weekdaysOf(String jadwal) {
    if (jadwal == daily) return const [1, 2, 3, 4, 5, 6, 7];
    final days = <int>{};
    for (final part in jadwal.split(',')) {
      final day = int.tryParse(part.trim());
      if (day != null && day >= 1 && day <= 7) days.add(day);
    }
    final sorted = days.toList()..sort();
    return sorted;
  }

  static String encodeWeekdays(Iterable<int> days) {
    final sorted = days.where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
    return sorted.join(',');
  }

  static String labelFor(String jadwal) {
    if (jadwal == daily) return 'Harian';
    final normalized = encodeWeekdays(weekdaysOf(jadwal));
    for (final entry in presets.entries) {
      if (entry.value == normalized) return entry.key;
    }
    if (normalized == '1,2,3,4,5,6,7') return 'Harian';
    if (normalized == '7') return 'Setiap Minggu';
    if (normalized.isEmpty) return 'Belum ada hari';
    return weekdaysOf(jadwal).map(nameOfDay).join(', ');
  }

  /// Parses `HH:mm` into `[hour, minute]`. Falls back to 19:00.
  static List<int> parseTime(String jam) {
    final parts = jam.split(':');
    if (parts.length != 2) return const [19, 0];
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return const [19, 0];
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return const [19, 0];
    }
    return [hour, minute];
  }

  static String formatTime(int hour, int minute) {
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  /// The next local date/time matching [jadwal] and [jam], strictly after
  /// [from] (defaults to now). Returns null when no day is selected.
  static DateTime? nextOccurrence(
    String jadwal,
    String jam, {
    DateTime? from,
  }) {
    final now = (from ?? DateTime.now()).toLocal();
    final time = parseTime(jam);
    final hour = time[0];
    final minute = time[1];

    if (jadwal == daily) {
      var candidate =
          DateTime(now.year, now.month, now.day, hour, minute);
      if (!candidate.isAfter(now)) {
        candidate = candidate.add(const Duration(days: 1));
      }
      return candidate;
    }

    final days = weekdaysOf(jadwal);
    if (days.isEmpty) return null;
    for (var offset = 0; offset <= 7; offset++) {
      final day = DateTime(now.year, now.month, now.day)
          .add(Duration(days: offset));
      if (!days.contains(day.weekday)) continue;
      final candidate = DateTime(
        day.year,
        day.month,
        day.day,
        hour,
        minute,
      );
      if (candidate.isAfter(now)) return candidate;
    }
    return null;
  }
}
