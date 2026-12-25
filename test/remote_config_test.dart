import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noteku_app/core/config/remote_config_provider.dart';
import 'package:noteku_app/core/config/remote_config_service.dart';
import 'package:noteku_app/core/config/server_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('RemoteConfig.fromJson membaca semua field config', () {
    final config = RemoteConfig.fromJson(const {
      'configVersion': 7,
      'features': {
        'quizFromPdf': false,
        'flashcardFlip': false,
        'reminderV2': true,
        'darkModeDefault': true,
        'aiGeneration': false,
      },
      'defaults': {
        'quizQuestionCount': 15,
        'aiFlashcardCount': 8,
        'reminderTime': '20:30',
        'maxMaterials': 12,
      },
      'content': {
        'welcomeMessage': 'Halo Ain!',
        'bannerText': 'Kuis baru!',
        'releaseNotes': 'Catatan rilis',
      },
      'ui': {'primaryColor': '#112233', 'showBanner': false},
    });

    expect(config.configVersion, 7);
    expect(config.features.quizFromPdf, isFalse);
    expect(config.features.flashcardFlip, isFalse);
    expect(config.features.reminderV2, isTrue);
    expect(config.features.darkModeDefault, isTrue);
    expect(config.features.aiGeneration, isFalse);
    expect(config.defaults.quizQuestionCount, 15);
    expect(config.defaults.aiFlashcardCount, 8);
    expect(config.defaults.reminderTime, '20:30');
    expect(config.defaults.maxMaterials, 12);
    expect(config.content.welcomeMessage, 'Halo Ain!');
    expect(config.content.bannerText, 'Kuis baru!');
    expect(config.content.releaseNotes, 'Catatan rilis');
    expect(config.ui.primaryColor, '#112233');
    expect(config.ui.showBanner, isFalse);
  });

  test('fetchConfig mem-parse respons 200 dari GET /v1/config', () async {
    Uri? requested;
    final service = RemoteConfigService(
      baseUrl: 'http://10.0.2.2:3000/',
      client: MockClient((request) async {
        requested = request.url;
        return http.Response(
          jsonEncode({
            'configVersion': 3,
            'features': {'quizFromPdf': false},
            'defaults': {'quizQuestionCount': 10},
            'content': {'welcomeMessage': 'Pesan server'},
            'ui': {'primaryColor': '#FF5500', 'showBanner': false},
          }),
          200,
        );
      }),
    );

    final config = await service.fetchConfig();
    expect(requested.toString(), 'http://10.0.2.2:3000/v1/config');
    expect(config, isNotNull);
    expect(config!.configVersion, 3);
    expect(config.features.quizFromPdf, isFalse);
    expect(config.content.welcomeMessage, 'Pesan server');
    expect(config.ui.primaryColor, '#FF5500');
    expect(config.ui.showBanner, isFalse);
  });

  test('fetchConfig mengembalikan null saat server error/offline', () async {
    final errorService = RemoteConfigService(
      client: MockClient((_) async => http.Response('error', 500)),
    );
    expect(await errorService.fetchConfig(), isNull);

    final offlineService = RemoteConfigService(
      client: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );
    expect(await offlineService.fetchConfig(), isNull);
  });

  test('saveConfig/loadLocalConfig memakai SharedPreferences remote_config',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = RemoteConfigService(preferences: prefs);

    expect(prefs.getString('remote_config'), isNull);
    final saved = RemoteConfig.fromJson(const {
      'configVersion': 4,
      'features': {'quizFromPdf': false},
      'content': {'welcomeMessage': 'Tersimpan lokal'},
      'ui': {'primaryColor': '#7C3AED', 'showBanner': false},
    });
    await service.saveConfig(saved);

    expect(prefs.getString('remote_config'), isNotNull);
    final loaded = await service.loadLocalConfig();
    expect(loaded.configVersion, 4);
    expect(loaded.features.quizFromPdf, isFalse);
    expect(loaded.content.welcomeMessage, 'Tersimpan lokal');
    expect(loaded.ui.showBanner, isFalse);
  });

  test('refresh menyimpan config server hanya bila configVersion lebih baru',
      () async {
    SharedPreferences.setMockInitialValues({
      'remote_config': jsonEncode({
        'configVersion': 5,
        'features': {'quizFromPdf': true},
        'content': {'welcomeMessage': 'Lokal versi 5'},
        'ui': {'primaryColor': '#7C3AED', 'showBanner': true},
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final service = RemoteConfigService(
      preferences: prefs,
      client: MockClient((request) async {
        expect(request.url.path, '/v1/config');
        return http.Response(
          jsonEncode({
            'configVersion': 6,
            'features': {'quizFromPdf': false},
            'content': {'welcomeMessage': 'Server versi 6'},
            'ui': {'primaryColor': '#112233', 'showBanner': false},
          }),
          200,
        );
      }),
    );
    final notifier = RemoteConfigNotifier(service);
    addTearDown(notifier.dispose);

    expect(notifier.state.configVersion, 1);
    await notifier.refresh();

    expect(notifier.state.configVersion, 6);
    expect(notifier.state.features.quizFromPdf, isFalse);
    expect(notifier.state.content.welcomeMessage, 'Server versi 6');
    final persisted = jsonDecode(prefs.getString('remote_config')!) as Map;
    expect(persisted['configVersion'], 6);
    expect((persisted['content'] as Map)['welcomeMessage'], 'Server versi 6');
  });

  test('refresh mengabaikan config server yang versinya tidak lebih baru',
      () async {
    SharedPreferences.setMockInitialValues({
      'remote_config': jsonEncode({
        'configVersion': 5,
        'features': {'quizFromPdf': true},
        'content': {'welcomeMessage': 'Lokal versi 5'},
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final service = RemoteConfigService(
      preferences: prefs,
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'configVersion': 4,
              'features': {'quizFromPdf': false},
              'content': {'welcomeMessage': 'Server versi 4'},
            }),
            200,
          )),
    );
    final notifier = RemoteConfigNotifier(service);
    addTearDown(notifier.dispose);

    await notifier.refresh();

    expect(notifier.state.configVersion, 5);
    expect(notifier.state.features.quizFromPdf, isTrue);
    expect(notifier.state.content.welcomeMessage, 'Lokal versi 5');
    final persisted = jsonDecode(prefs.getString('remote_config')!) as Map;
    expect(persisted['configVersion'], 5);
  });

  test('refresh saat offline memakai config lokal dan tidak menghapus state',
      () async {
    SharedPreferences.setMockInitialValues({
      'remote_config': jsonEncode({
        'configVersion': 5,
        'features': {'quizFromPdf': false},
        'content': {'welcomeMessage': 'Tetap dari cache'},
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final service = RemoteConfigService(
      preferences: prefs,
      client: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );
    final notifier = RemoteConfigNotifier(service);
    addTearDown(notifier.dispose);

    await notifier.refresh();

    expect(notifier.state.configVersion, 5);
    expect(notifier.state.features.quizFromPdf, isFalse);
    expect(notifier.state.content.welcomeMessage, 'Tetap dari cache');
    expect(prefs.getString('remote_config'), isNotNull);
  });

  test('refresh menandai status server terhubung saat config berhasil diambil',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = RemoteConfigService(
      preferences: prefs,
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'configVersion': 2,
              'features': {'aiGeneration': true}
            }),
            200,
          )),
    );
    final status = ServerStatusNotifier();
    final notifier = RemoteConfigNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    expect(status.state, ServerConnectionStatus.checking);
    await notifier.refresh();

    expect(status.state, ServerConnectionStatus.connected);
    expect(notifier.state.configVersion, 2);
    expect(notifier.state.features.aiGeneration, isTrue);
  });

  test('refresh menandai status server offline saat koneksi gagal', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final service = RemoteConfigService(
      preferences: prefs,
      client: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );
    final status = ServerStatusNotifier()..markConnected();
    final notifier = RemoteConfigNotifier(service, serverStatus: status);
    addTearDown(notifier.dispose);
    addTearDown(status.dispose);

    await notifier.refresh();

    expect(status.state, ServerConnectionStatus.offline);
  });
}
