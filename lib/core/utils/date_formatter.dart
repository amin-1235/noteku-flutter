import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Indonesian date, duration and file-size formatting helpers.
class DateFormatter {
  DateFormatter._();

  static const String locale = 'id_ID';
  static bool _initialized = false;

  /// Loads Indonesian date symbols. Called once in `main()`.
  static Future<void> init() async {
    if (_initialized) return;
    await initializeDateFormatting(locale, null);
    _initialized = true;
  }

  static String formatShort(DateTime date) {
    return DateFormat('d MMM', locale).format(date.toLocal());
  }

  static String formatDate(DateTime date) {
    return DateFormat('d MMMM yyyy', locale).format(date.toLocal());
  }

  static String formatFull(DateTime date) {
    return DateFormat('EEEE, d MMMM yyyy', locale).format(date.toLocal());
  }

  static String formatTime(DateTime date) {
    return DateFormat('HH:mm').format(date.toLocal());
  }

  static String formatDateTime(DateTime date) {
    return DateFormat('d MMM yyyy • HH:mm', locale).format(date.toLocal());
  }

  static String formatRelative(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final difference = today.difference(day).inDays;
    if (difference == 0) return 'Hari ini, ${formatTime(local)}';
    if (difference == 1) return 'Kemarin, ${formatTime(local)}';
    return formatDateTime(local);
  }

  /// Compact timer format: `mm:ss` or `h:mm:ss`.
  static String formatClock(int totalSeconds) {
    final seconds = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  /// Formats the next reminder occurrence as "Hari ini", "Besok", or a date.
  static String formatNext(DateTime? date) {
    if (date == null) return 'Belum dijadwalkan';
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final difference = day.difference(today).inDays;
    final time = formatTime(local);
    if (difference == 0) return 'Hari ini, $time';
    if (difference == 1) return 'Besok, $time';
    return '${formatShort(local)}, $time';
  }

  static String formatDuration(int totalSeconds) {
    final seconds = totalSeconds < 0 ? 0 : totalSeconds;
    if (seconds < 60) return '$seconds detik';
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    if (minutes < 60) {
      return remainingSeconds == 0
          ? '$minutes menit'
          : '$minutes menit $remainingSeconds detik';
    }
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return remainingMinutes == 0
        ? '$hours jam'
        : '$hours jam $remainingMinutes menit';
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
  }
}
