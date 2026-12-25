import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/database_helper.dart';
import 'core/notifications/notification_service.dart';
import 'core/utils/date_formatter.dart';
import 'features/reminders/data/reminder_dao.dart';
import 'shared/providers/app_providers.dart';

/// NoteKu entry point.
///
/// Boot order:
/// 1. Bind Flutter + load Indonesian date formatting.
/// 2. Open/seed the local SQLite database (offline-first data ready first).
/// 3. Initialize local reminder notifications (failures never block startup).
/// 4. Reschedule active reminders when notifications are enabled.
/// 5. Run the app; [UpdateGate] then refreshes remote config and checks the
///    login token before showing Dashboard or LoginScreen.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await DateFormatter.init();
  await DatabaseHelper.instance.init();

  final prefs = await SharedPreferences.getInstance();

  try {
    await NotificationService.init();
    final notificationsEnabled =
        prefs.getBool(AppSettingsState.notificationsKey) ?? true;
    if (notificationsEnabled) {
      final activeReminders = await ReminderDao().getActive();
      await ReminderNotificationService.instance.rescheduleAll(
        activeReminders,
      );
    }
  } catch (error) {
    debugPrint('main: gagal menyiapkan notifikasi pengingat ($error)');
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const NoteKuApp(),
    ),
  );
}
