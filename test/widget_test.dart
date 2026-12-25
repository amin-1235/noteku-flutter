import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/core/theme/app_theme.dart';
import 'package:noteku_app/core/utils/date_formatter.dart';
import 'package:noteku_app/core/widgets/note_tile.dart';
import 'package:noteku_app/core/widgets/quick_access_card.dart';
import 'package:noteku_app/core/widgets/stat_card.dart';
import 'package:noteku_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:noteku_app/features/notes/presentation/note_form_screen.dart';
import 'package:noteku_app/shared/models/course.dart';
import 'package:noteku_app/shared/providers/app_providers.dart';
import 'package:noteku_app/shared/models/note.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
  );
}

void main() {
  setUpAll(() async {
    await DateFormatter.init();
  });

  testWidgets('StatCard menampilkan label, nilai, dan dapat ditekan', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 180,
          height: 130,
          child: StatCard(
            icon: Icons.sticky_note_2_rounded,
            label: 'Total Catatan',
            value: '12',
            color: AppTheme.light.colorScheme.primary,
            onTap: () => tapped++,
          ),
        ),
      ),
    );

    expect(find.text('Total Catatan'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.byIcon(Icons.sticky_note_2_rounded), findsOneWidget);

    await tester.tap(find.text('12'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('QuickAccessCard menampilkan label dan memanggil onTap', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 90,
          height: 130,
          child: QuickAccessCard(
            icon: Icons.edit_note_rounded,
            label: 'Tambah Catatan',
            color: AppTheme.light.colorScheme.primary,
            onTap: () => tapped++,
          ),
        ),
      ),
    );

    expect(find.text('Tambah Catatan'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.edit_note_rounded));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('NoteTile menampilkan judul, kategori Umum, dan tanggal relatif', (tester) async {
    final now = DateTime.now();
    final note = Note(
      id: 1,
      title: 'Rangkuman Normalisasi',
      content: 'Normalisasi basis data mengurangi duplikasi informasi.',
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(_wrap(NoteTile(note: note)));

    expect(find.text('Rangkuman Normalisasi'), findsOneWidget);
    expect(find.text('Umum'), findsOneWidget);
    expect(find.textContaining('Hari ini'), findsOneWidget);
  });

  testWidgets('NoteTile menampilkan nama mata kuliah dan aksi menu tiga titik', (tester) async {
    final now = DateTime.now();
    var editTapped = 0;
    var deleteTapped = 0;

    final note = Note(
      id: 2,
      title: 'Query Terstruktur',
      content: 'Operasi join menggabungkan beberapa tabel.',
      courseId: 3,
      courseName: 'Basis Data',
      courseColor: '#7C3AED',
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      _wrap(
        NoteTile(
          note: note,
          onEdit: () => editTapped++,
          onDelete: () => deleteTapped++,
        ),
      ),
    );

    expect(find.text('Basis Data'), findsOneWidget);
    expect(find.text('Query Terstruktur'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Hapus'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(editTapped, 1);

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(deleteTapped, 1);
  });

  testWidgets('Kartu statistik dashboard membuka tab yang benar', (tester) async {
    final container = ProviderContainer(
      overrides: [
        dashboardStatsProvider.overrideWith(
          (ref) async => const DashboardStats(
            totalNotes: 4,
            totalCourses: 6,
            totalQuizzes: 1,
            activeReminders: 0,
          ),
        ),
        recentNotesProvider.overrideWith((ref) async => const <Note>[]),
        profileProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total Catatan'), findsOneWidget);
    expect(find.text('Mata Kuliah'), findsWidgets);
    expect(find.text('Kuis Tersedia'), findsOneWidget);

    await tester.ensureVisible(find.text('Total Catatan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Total Catatan'));
    await tester.pump();
    expect(container.read(selectedTabProvider), 1, reason: 'Total Catatan harus membuka tab Catatan');

    container.read(selectedTabProvider.notifier).state = 0;
    await tester.pump();
    await tester.ensureVisible(find.text('Kuis Tersedia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kuis Tersedia'));
    await tester.pump();
    expect(container.read(selectedTabProvider), 3, reason: 'Kuis Tersedia harus membuka tab Kuis');
  });

  testWidgets('Pesan validasi form catatan hilang setelah pengguna mengetik', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coursesProvider.overrideWith((ref) async => const <Course>[]),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const NoteFormScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan Catatan'));
    await tester.pump();
    expect(find.text('Judul catatan tidak boleh kosong'), findsOneWidget);
    expect(find.text('Isi catatan tidak boleh kosong'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Catatan baru');
    await tester.pump();
    expect(find.text('Judul catatan tidak boleh kosong'), findsNothing);
    expect(find.text('Isi catatan tidak boleh kosong'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).last, 'Isi catatan baru');
    await tester.pump();
    expect(find.text('Isi catatan tidak boleh kosong'), findsNothing);
  });
}
