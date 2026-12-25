import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noteku_app/core/config/server_status.dart';
import 'package:noteku_app/core/widgets/server_status_badge.dart';

void main() {
  testWidgets(
      'ServerStatusBadge menampilkan sinyal menghubungkan/terhubung/offline',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: Center(child: ServerStatusBadge())),
        ),
      ),
    );

    expect(find.text('Menghubungkan...'), findsOneWidget);
    expect(find.byIcon(Icons.sync_rounded), findsOneWidget);

    container.read(serverStatusProvider.notifier).markConnected();
    await tester.pump();
    expect(find.text('Server terhubung'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_rounded), findsOneWidget);

    container.read(serverStatusProvider.notifier).markOffline();
    await tester.pump();
    expect(find.text('Server offline'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
  });
}
