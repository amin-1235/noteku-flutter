import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/database_helper.dart';
import '../../features/courses/data/course_dao.dart';
import '../../features/flashcards/data/flashcard_dao.dart';
import '../../features/materials/data/material_dao.dart';
import '../../features/notes/data/note_dao.dart';
import '../../features/notes/data/note_repository.dart';
import '../../features/quiz/data/quiz_dao.dart';
import '../../features/reminders/data/reminder_dao.dart';
import '../models/course.dart';
import '../models/flashcard.dart';
import '../models/material.dart';
import '../models/note.dart';
import '../models/quiz.dart';
import '../models/reminder.dart';

// ---------------------------------------------------------------------------
// Dependency injection
// ---------------------------------------------------------------------------

/// Overridden in `main()` with the loaded [SharedPreferences] instance so that
/// settings are available synchronously from the very first frame.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError(
    'sharedPreferencesProvider harus di-override di ProviderScope.',
  );
});

final databaseHelperProvider = Provider<DatabaseHelper>(
  (ref) => DatabaseHelper.instance,
);

final noteDaoProvider = Provider<NoteDao>(
  (ref) => NoteDao(helper: ref.watch(databaseHelperProvider)),
);

final noteRepositoryProvider = Provider<NoteRepository>(
  (ref) => NoteRepository(dao: ref.watch(noteDaoProvider)),
);

final courseDaoProvider = Provider<CourseDao>(
  (ref) => CourseDao(helper: ref.watch(databaseHelperProvider)),
);

final materialDaoProvider = Provider<MaterialDao>(
  (ref) => MaterialDao(helper: ref.watch(databaseHelperProvider)),
);

final flashcardDaoProvider = Provider<FlashcardDao>(
  (ref) => FlashcardDao(helper: ref.watch(databaseHelperProvider)),
);

final quizDaoProvider = Provider<QuizDao>(
  (ref) => QuizDao(helper: ref.watch(databaseHelperProvider)),
);

final reminderDaoProvider = Provider<ReminderDao>(
  (ref) => ReminderDao(helper: ref.watch(databaseHelperProvider)),
);

// ---------------------------------------------------------------------------
// Data providers (SQLite is the single source of truth)
// ---------------------------------------------------------------------------

final profileProvider = FutureProvider<AppUser?>((ref) {
  return ref.watch(databaseHelperProvider).getUser();
});

final notesProvider = FutureProvider<List<Note>>((ref) {
  return ref.watch(noteRepositoryProvider).getNotes();
});

final recentNotesProvider = FutureProvider<List<Note>>((ref) {
  return ref.watch(noteRepositoryProvider).getRecentNotes(limit: 3);
});

final noteByIdProvider = FutureProvider.family<Note?, int>((ref, noteId) {
  return ref.watch(noteRepositoryProvider).getNote(noteId);
});

final coursesProvider = FutureProvider<List<Course>>((ref) {
  return ref.watch(courseDaoProvider).getAll();
});

final materialsProvider = FutureProvider<List<StudyMaterial>>((ref) {
  return ref.watch(materialDaoProvider).getAll();
});

final flashcardsProvider = FutureProvider<List<Flashcard>>((ref) {
  return ref.watch(flashcardDaoProvider).getAll();
});

final quizzesProvider = FutureProvider<List<Quiz>>((ref) {
  return ref.watch(quizDaoProvider).getAllQuizzes();
});

final quizQuestionsProvider =
    FutureProvider.family<List<QuizQuestion>, int>((ref, quizId) {
  return ref.watch(quizDaoProvider).getQuestions(quizId);
});

final quizLatestResultProvider =
    FutureProvider.family<QuizResult?, int>((ref, quizId) {
  return ref.watch(quizDaoProvider).getLatestResult(quizId);
});

final quizHistoryProvider = FutureProvider<List<QuizResult>>((ref) {
  return ref.watch(quizDaoProvider).getResults();
});

final remindersProvider = FutureProvider<List<Reminder>>((ref) {
  return ref.watch(reminderDaoProvider).getAll();
});

/// Aggregated numbers shown in the dashboard's 2x2 stat grid.
class DashboardStats {
  const DashboardStats({
    this.totalNotes = 0,
    this.totalCourses = 0,
    this.totalQuizzes = 0,
    this.activeReminders = 0,
  });

  final int totalNotes;
  final int totalCourses;
  final int totalQuizzes;
  final int activeReminders;

  static const DashboardStats empty = DashboardStats();
}

final dashboardStatsProvider = FutureProvider<DashboardStats>((ref) async {
  final notes = ref.watch(noteRepositoryProvider);
  final courses = ref.watch(courseDaoProvider);
  final quizzes = ref.watch(quizDaoProvider);
  final reminders = ref.watch(reminderDaoProvider);
  final values = await Future.wait<int>([
    notes.countNotes(),
    courses.count(),
    quizzes.countQuizzes(),
    reminders.countActive(),
  ]);
  return DashboardStats(
    totalNotes: values[0],
    totalCourses: values[1],
    totalQuizzes: values[2],
    activeReminders: values[3],
  );
});

/// Invalidates every read model after a mutation so all tabs stay in sync.
void invalidateAllData(WidgetRef ref) {
  ref.invalidate(notesProvider);
  ref.invalidate(recentNotesProvider);
  ref.invalidate(coursesProvider);
  ref.invalidate(materialsProvider);
  ref.invalidate(flashcardsProvider);
  ref.invalidate(quizzesProvider);
  ref.invalidate(quizHistoryProvider);
  ref.invalidate(remindersProvider);
  ref.invalidate(dashboardStatsProvider);
  ref.invalidate(profileProvider);
}

void refreshAfterNoteChange(WidgetRef ref, {int? noteId}) {
  if (noteId != null) ref.invalidate(noteByIdProvider(noteId));
  ref.invalidate(notesProvider);
  ref.invalidate(recentNotesProvider);
  ref.invalidate(coursesProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterCourseChange(WidgetRef ref) {
  invalidateAllData(ref);
}

void refreshAfterMaterialChange(WidgetRef ref) {
  ref.invalidate(materialsProvider);
  ref.invalidate(coursesProvider);
  ref.invalidate(quizzesProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterFlashcardChange(WidgetRef ref) {
  ref.invalidate(flashcardsProvider);
  ref.invalidate(coursesProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterQuizCreated(WidgetRef ref, int quizId) {
  ref.invalidate(quizzesProvider);
  ref.invalidate(quizQuestionsProvider(quizId));
  ref.invalidate(quizLatestResultProvider(quizId));
  ref.invalidate(quizHistoryProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterQuizFinished(WidgetRef ref, int quizId) {
  ref.invalidate(quizzesProvider);
  ref.invalidate(quizQuestionsProvider(quizId));
  ref.invalidate(quizLatestResultProvider(quizId));
  ref.invalidate(quizHistoryProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterQuizDeleted(WidgetRef ref, int quizId) {
  ref.invalidate(quizQuestionsProvider(quizId));
  ref.invalidate(quizLatestResultProvider(quizId));
  ref.invalidate(quizzesProvider);
  ref.invalidate(quizHistoryProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterReminderChange(WidgetRef ref) {
  ref.invalidate(remindersProvider);
  ref.invalidate(dashboardStatsProvider);
}

void refreshAfterProfileChange(WidgetRef ref) {
  ref.invalidate(profileProvider);
}

// ---------------------------------------------------------------------------
// App settings (theme, notifications, language, app lock)
// ---------------------------------------------------------------------------

/// Immutable settings snapshot stored in [SharedPreferences].
@immutable
class AppSettingsState {
  const AppSettingsState({
    this.themeMode = ThemeMode.system,
    this.notificationsEnabled = true,
    this.language = 'id',
    this.appLockEnabled = false,
    this.pinHash = '',
  });

  static const String themeModeKey = 'noteku.theme_mode';
  static const String notificationsKey = 'noteku.notifications_enabled';
  static const String languageKey = 'noteku.language';
  static const String appLockEnabledKey = 'noteku.app_lock_enabled';
  static const String pinHashKey = 'noteku.app_lock_pin_hash';

  final ThemeMode themeMode;
  final bool notificationsEnabled;
  final String language;
  final bool appLockEnabled;
  final String pinHash;

  String get themeLabel {
    switch (themeMode) {
      case ThemeMode.light:
        return 'Terang';
      case ThemeMode.dark:
        return 'Gelap';
      case ThemeMode.system:
        return 'Otomatis';
    }
  }

  String get languageLabel => language == 'en' ? 'English' : 'Bahasa Indonesia';

  AppSettingsState copyWith({
    ThemeMode? themeMode,
    bool? notificationsEnabled,
    String? language,
    bool? appLockEnabled,
    String? pinHash,
  }) {
    return AppSettingsState(
      themeMode: themeMode ?? this.themeMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      language: language ?? this.language,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      pinHash: pinHash ?? this.pinHash,
    );
  }
}

/// Reads and persists app settings and keeps side effects (notifications,
/// PIN hashing) in one place.
class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  AppSettingsNotifier(this._ref) : super(_read(_ref.read(sharedPreferencesProvider)));

  final Ref _ref;

  SharedPreferences get _prefs => _ref.read(sharedPreferencesProvider);

  static AppSettingsState _read(SharedPreferences prefs) {
    var themeMode = ThemeMode.system;
    final storedTheme = prefs.getString(AppSettingsState.themeModeKey);
    for (final mode in ThemeMode.values) {
      if (mode.name == storedTheme) {
        themeMode = mode;
        break;
      }
    }
    final pinHash = prefs.getString(AppSettingsState.pinHashKey) ?? '';
    final lockRequested = prefs.getBool(AppSettingsState.appLockEnabledKey) ?? false;
    return AppSettingsState(
      themeMode: themeMode,
      notificationsEnabled:
          prefs.getBool(AppSettingsState.notificationsKey) ?? true,
      language: prefs.getString(AppSettingsState.languageKey) ?? 'id',
      appLockEnabled: lockRequested && pinHash.isNotEmpty,
      pinHash: pinHash,
    );
  }

  String _hashPin(String pin) => sha256.convert(utf8.encode(pin)).toString();

  bool _isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.themeMode == mode) return;
    state = state.copyWith(themeMode: mode);
    await _prefs.setString(AppSettingsState.themeModeKey, mode.name);
  }

  Future<void> setLanguage(String language) async {
    if (state.language == language) return;
    state = state.copyWith(language: language);
    await _prefs.setString(AppSettingsState.languageKey, language);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    if (state.notificationsEnabled == enabled) return;
    state = state.copyWith(notificationsEnabled: enabled);
    await _prefs.setBool(AppSettingsState.notificationsKey, enabled);
    try {
      if (enabled) {
        await ReminderNotificationService.instance.requestPermission();
        final active = await _ref.read(reminderDaoProvider).getActive();
        await ReminderNotificationService.instance.rescheduleAll(active);
      } else {
        await ReminderNotificationService.instance.cancelAll();
      }
    } catch (error) {
      debugPrint('AppSettingsNotifier: sinkronisasi notifikasi gagal ($error)');
    }
  }

  Future<void> enableAppLock(String pin) async {
    if (!_isValidPin(pin)) {
      throw ArgumentError('PIN harus terdiri dari 4 angka');
    }
    final hash = _hashPin(pin);
    await _prefs.setString(AppSettingsState.pinHashKey, hash);
    await _prefs.setBool(AppSettingsState.appLockEnabledKey, true);
    state = state.copyWith(appLockEnabled: true, pinHash: hash);
  }

  Future<void> changeAppLockPin(String pin) async {
    if (!_isValidPin(pin)) {
      throw ArgumentError('PIN harus terdiri dari 4 angka');
    }
    final hash = _hashPin(pin);
    await _prefs.setString(AppSettingsState.pinHashKey, hash);
    state = state.copyWith(pinHash: hash, appLockEnabled: true);
  }

  bool verifyAppLockPin(String pin) {
    if (state.pinHash.isEmpty || !_isValidPin(pin)) return false;
    return _hashPin(pin) == state.pinHash;
  }

  Future<void> disableAppLock() async {
    await _prefs.remove(AppSettingsState.pinHashKey);
    await _prefs.setBool(AppSettingsState.appLockEnabledKey, false);
    state = state.copyWith(appLockEnabled: false, pinHash: '');
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>(
  (ref) => AppSettingsNotifier(ref),
);

// ---------------------------------------------------------------------------
// UI state
// ---------------------------------------------------------------------------

/// Selected bottom navigation tab: 0 Dashboard, 1 Catatan, 2 Mata Kuliah,
/// 3 Kuis, 4 Pengaturan.
final selectedTabProvider = StateProvider<int>((ref) => 0);
