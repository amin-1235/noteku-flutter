import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/remote_config_provider.dart';
import 'core/constants/app_colors.dart';
import 'core/updater/update_gate.dart';
import 'core/theme/app_theme.dart';
import 'features/courses/presentation/courses_screen.dart';
import 'features/dashboard/presentation/dashboard_screen.dart';
import 'features/notes/presentation/notes_screen.dart';
import 'features/quiz/presentation/quiz_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'shared/providers/app_providers.dart';

/// Root widget: Material 3 theme (light/dark/auto), the update gate around the
/// main shell, and the optional app-lock overlay.
class NoteKuApp extends ConsumerStatefulWidget {
  const NoteKuApp({super.key});

  @override
  ConsumerState<NoteKuApp> createState() => _NoteKuAppState();
}

class _NoteKuAppState extends ConsumerState<NoteKuApp>
    with WidgetsBindingObserver {
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = ref.read(appSettingsProvider).appLockEnabled;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden) {
      return;
    }
    if (_locked) return;
    final enabled = ref.read(appSettingsProvider).appLockEnabled;
    if (enabled && mounted) {
      setState(() => _locked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockEnabled = ref.watch(
      appSettingsProvider.select((settings) => settings.appLockEnabled),
    );
    final remoteConfig = ref.watch(remoteConfigProvider);
    final primaryColor = AppColors.fromHex(remoteConfig.ui.primaryColor);
    final showLock = _locked && lockEnabled;

    return MaterialApp(
      title: 'NoteKu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightWithPrimary(primaryColor),
      darkTheme: AppTheme.darkWithPrimary(primaryColor),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        return Stack(
          children: [
            if (child != null) child,
            if (showLock)
              Positioned.fill(
                child: _AppLockScreen(
                  onUnlocked: () {
                    if (mounted) setState(() => _locked = false);
                  },
                ),
              ),
          ],
        );
      },
      home: const UpdateGate(child: MainShell()),
    );
  }
}

/// PIN lock screen shown over the whole app when the app lock is enabled and
/// NoteKu returns from the background.
class _AppLockScreen extends ConsumerStatefulWidget {
  const _AppLockScreen({required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  ConsumerState<_AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<_AppLockScreen> {
  final TextEditingController _pinController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pinController.text;
    if (pin.length != 4) {
      setState(() => _error = 'PIN harus terdiri dari 4 angka');
      return;
    }
    final valid = ref.read(appSettingsProvider.notifier).verifyAppLockPin(pin);
    if (!valid) {
      setState(() {
        _error = 'PIN salah. Coba lagi.';
        _pinController.clear();
      });
      return;
    }
    FocusScope.of(context).unfocus();
    widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 30,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.07)
                        : theme.colorScheme.outlineVariant,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
                        ),
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'NoteKu Terkunci',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Masukkan PIN 4 digit untuk membuka catatan dan materi '
                      'belajarmu.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _pinController,
                      autofocus: true,
                      obscureText: true,
                      obscuringCharacter: '•',
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        letterSpacing: 12,
                        fontWeight: FontWeight.w800,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: InputDecoration(
                        hintText: '••••',
                        counterText: '',
                        prefixIcon: const Icon(Icons.pin_outlined),
                        errorText: _error,
                      ),
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.lock_open_rounded, size: 19),
                        label: const Text('Buka NoteKu'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom-navigation shell with the five main tabs. Tabs stay alive inside an
/// [IndexedStack] so scroll positions and in-progress forms are preserved.
class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  /// Logical tab ids: 0 Dashboard, 1 Catatan, 2 Mata Kuliah, 3 Kuis,
  /// 4 Pengaturan. The Kuis tab (id 3) is hidden when the remote config
  /// disables `features.quizFromPdf`.
  static const List<Widget> _screens = [
    DashboardScreen(),
    NotesScreen(),
    CoursesScreen(),
    QuizScreen(),
    SettingsScreen(),
  ];

  static const List<String> _labels = [
    'Dashboard',
    'Catatan',
    'Mata Kuliah',
    'Kuis',
    'Pengaturan',
  ];

  static const List<IconData> _icons = [
    Icons.space_dashboard_outlined,
    Icons.description_outlined,
    Icons.menu_book_outlined,
    Icons.quiz_outlined,
    Icons.settings_outlined,
  ];

  static const List<IconData> _selectedIcons = [
    Icons.space_dashboard_rounded,
    Icons.description_rounded,
    Icons.menu_book_rounded,
    Icons.quiz_rounded,
    Icons.settings_rounded,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final quizEnabled = ref.watch(
      remoteConfigProvider.select((config) => config.features.quizFromPdf),
    );
    final visibleIds = <int>[
      0,
      1,
      2,
      if (quizEnabled) 3,
      4,
    ];
    final rawIndex = ref.watch(selectedTabProvider);
    var logicalIndex =
        rawIndex >= 0 && rawIndex < _screens.length ? rawIndex : 0;
    if (!quizEnabled && logicalIndex == 3) logicalIndex = 0;
    final visiblePosition = visibleIds.indexOf(logicalIndex);
    final index = visiblePosition < 0 ? 0 : visiblePosition;

    return PopScope(
      canPop: logicalIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && logicalIndex != 0) {
          ref.read(selectedTabProvider.notifier).state = 0;
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: IndexedStack(
          index: index,
          children: [
            for (final id in visibleIds) _screens[id],
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              top: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (value) {
              final logicalId = visibleIds[value];
              ref.read(selectedTabProvider.notifier).state = logicalId;
            },
            destinations: [
              for (final id in visibleIds)
                NavigationDestination(
                  icon: Icon(_icons[id]),
                  selectedIcon: Icon(_selectedIcons[id]),
                  label: _labels[id],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
