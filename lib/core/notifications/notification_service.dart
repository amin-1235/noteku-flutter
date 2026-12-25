import '../../features/reminders/data/reminder_dao.dart';

/// Thin bootstrap facade for local study-reminder notifications.
class NotificationService {
  NotificationService._();

  /// Initializes timezone data and the local notifications plugin.
  static Future<void> init() => ReminderNotificationService.instance.init();
}
