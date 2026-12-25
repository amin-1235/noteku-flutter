import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Base URL of the NoteKu data/auth API.
///
/// Override at build time with:
/// `flutter build apk --dart-define=API_BASE_URL=https://api.noteku.com`
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:3000',
);

/// Feature switches pushed by the server.
@immutable
class RemoteConfigFeatures {
  const RemoteConfigFeatures({
    this.quizFromPdf = true,
    this.flashcardFlip = true,
    this.reminderV2 = true,
    this.darkModeDefault = false,
    this.aiGeneration = true,
  });

  final bool quizFromPdf;
  final bool flashcardFlip;
  final bool reminderV2;
  final bool darkModeDefault;

  /// Enables creating quizzes and flashcards with the server AI endpoint.
  final bool aiGeneration;

  factory RemoteConfigFeatures.fromJson(Map<String, dynamic> json) {
    return RemoteConfigFeatures(
      quizFromPdf: _asBool(json['quizFromPdf'], true),
      flashcardFlip: _asBool(json['flashcardFlip'], true),
      reminderV2: _asBool(json['reminderV2'], true),
      darkModeDefault: _asBool(json['darkModeDefault'], false),
      aiGeneration: _asBool(json['aiGeneration'], true),
    );
  }

  Map<String, dynamic> toJson() => {
        'quizFromPdf': quizFromPdf,
        'flashcardFlip': flashcardFlip,
        'reminderV2': reminderV2,
        'darkModeDefault': darkModeDefault,
        'aiGeneration': aiGeneration,
      };
}

/// Default values for app behaviour that can be tuned remotely.
@immutable
class RemoteConfigDefaults {
  const RemoteConfigDefaults({
    this.quizQuestionCount = 5,
    this.aiFlashcardCount = 5,
    this.reminderTime = '19:00',
    this.maxMaterials = 50,
  });

  final int quizQuestionCount;

  /// Default number of flashcards requested from the AI generator.
  final int aiFlashcardCount;
  final String reminderTime;
  final int maxMaterials;

  factory RemoteConfigDefaults.fromJson(Map<String, dynamic> json) {
    return RemoteConfigDefaults(
      quizQuestionCount: _asInt(json['quizQuestionCount'], 5),
      aiFlashcardCount: _asInt(json['aiFlashcardCount'], 5),
      reminderTime: _asString(json['reminderTime'], '19:00'),
      maxMaterials: _asInt(json['maxMaterials'], 50),
    );
  }

  Map<String, dynamic> toJson() => {
        'quizQuestionCount': quizQuestionCount,
        'aiFlashcardCount': aiFlashcardCount,
        'reminderTime': reminderTime,
        'maxMaterials': maxMaterials,
      };
}

/// Text content that can be changed on the server without shipping a new APK.
@immutable
class RemoteConfigContent {
  const RemoteConfigContent({
    this.welcomeMessage = 'Siap belajar hari ini?',
    this.bannerText = 'Kuis & Flashcard Otomatis dengan AI!',
    this.releaseNotes = '',
  });

  final String welcomeMessage;
  final String bannerText;
  final String releaseNotes;

  factory RemoteConfigContent.fromJson(Map<String, dynamic> json) {
    return RemoteConfigContent(
      welcomeMessage: _asString(
        json['welcomeMessage'],
        'Siap belajar hari ini?',
        allowEmpty: false,
      ),
      bannerText: _asString(
        json['bannerText'],
        'Kuis & Flashcard Otomatis dengan AI!',
        allowEmpty: false,
      ),
      releaseNotes: _asString(json['releaseNotes'], '', allowEmpty: true),
    );
  }

  Map<String, dynamic> toJson() => {
        'welcomeMessage': welcomeMessage,
        'bannerText': bannerText,
        'releaseNotes': releaseNotes,
      };
}

/// Visual settings controlled remotely.
@immutable
class RemoteConfigUi {
  const RemoteConfigUi({
    this.primaryColor = '#7C3AED',
    this.showBanner = true,
  });

  final String primaryColor;
  final bool showBanner;

  factory RemoteConfigUi.fromJson(Map<String, dynamic> json) {
    return RemoteConfigUi(
      primaryColor: _asString(json['primaryColor'], '#7C3AED'),
      showBanner: _asBool(json['showBanner'], true),
    );
  }

  Map<String, dynamic> toJson() => {
        'primaryColor': primaryColor,
        'showBanner': showBanner,
      };
}

/// Remote configuration document fetched from `GET /v1/config`.
@immutable
class RemoteConfig {
  const RemoteConfig({
    required this.configVersion,
    this.features = const RemoteConfigFeatures(),
    this.defaults = const RemoteConfigDefaults(),
    this.content = const RemoteConfigContent(),
    this.ui = const RemoteConfigUi(),
  });

  final int configVersion;
  final RemoteConfigFeatures features;
  final RemoteConfigDefaults defaults;
  final RemoteConfigContent content;
  final RemoteConfigUi ui;

  factory RemoteConfig.defaultConfig() => const RemoteConfig(configVersion: 1);

  factory RemoteConfig.fromJson(Map<String, dynamic> json) {
    return RemoteConfig(
      configVersion: _asInt(json['configVersion'], 1),
      features: RemoteConfigFeatures.fromJson(_asMap(json['features'])),
      defaults: RemoteConfigDefaults.fromJson(_asMap(json['defaults'])),
      content: RemoteConfigContent.fromJson(_asMap(json['content'])),
      ui: RemoteConfigUi.fromJson(_asMap(json['ui'])),
    );
  }

  Map<String, dynamic> toJson() => {
        'configVersion': configVersion,
        'features': features.toJson(),
        'defaults': defaults.toJson(),
        'content': content.toJson(),
        'ui': ui.toJson(),
      };
}

/// Loads, persists and refreshes [RemoteConfig].
///
/// Every network failure, timeout (3 seconds max) or malformed payload is
/// swallowed and reported as `null`/defaults so the app can always start
/// offline.
class RemoteConfigService {
  RemoteConfigService({
    http.Client? client,
    Connectivity? connectivity,
    SharedPreferences? preferences,
    String baseUrl = apiBaseUrl,
  })  : _client = client ?? http.Client(),
        _connectivity = connectivity ?? Connectivity(),
        _preferences = preferences,
        _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  static const String prefsKey = 'remote_config';
  static const Duration fetchTimeout = Duration(seconds: 3);

  final http.Client _client;
  final Connectivity _connectivity;
  final SharedPreferences? _preferences;
  final String _baseUrl;

  Future<SharedPreferences> _prefs() async =>
      _preferences ?? await SharedPreferences.getInstance();

  /// `GET {API_BASE_URL}/v1/config` with a hard 3-second budget.
  ///
  /// Returns `null` when offline, when the server is unreachable, on timeout,
  /// on non-200 responses, or when the body is not valid config JSON.
  Future<RemoteConfig?> fetchConfig() async {
    try {
      return await _fetchConfig().timeout(fetchTimeout);
    } catch (error) {
      debugPrint('RemoteConfigService: gagal mengambil config ($error)');
      return null;
    }
  }

  Future<RemoteConfig?> _fetchConfig() async {
    if (!await _hasInternet()) {
      debugPrint('RemoteConfigService: offline, memakai config lokal');
      return null;
    }
    final uri = Uri.parse('$_baseUrl/v1/config');
    final response = await _client.get(
      uri,
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      debugPrint(
        'RemoteConfigService: HTTP ${response.statusCode} dari $uri',
      );
      return null;
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      debugPrint('RemoteConfigService: payload config bukan objek JSON');
      return null;
    }
    return RemoteConfig.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<bool> _hasInternet() async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty) return true;
      return results.any((result) => result != ConnectivityResult.none);
    } catch (error) {
      // Connectivity plugin may be unavailable (tests/desktop). Let the HTTP
      // request itself decide; it is still bounded by the 3-second timeout.
      debugPrint('RemoteConfigService: cek konektivitas dilewati ($error)');
      return true;
    }
  }

  /// Reads the persisted config from SharedPreferences.
  Future<RemoteConfig> loadLocalConfig() async {
    try {
      final prefs = await _prefs();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.trim().isEmpty) {
        return RemoteConfig.defaultConfig();
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return RemoteConfig.defaultConfig();
      return RemoteConfig.fromJson(Map<String, dynamic>.from(decoded));
    } catch (error) {
      debugPrint('RemoteConfigService: config lokal rusak ($error)');
      return RemoteConfig.defaultConfig();
    }
  }

  /// Persists [config] as JSON under the `remote_config` key.
  Future<void> saveConfig(RemoteConfig config) async {
    try {
      final prefs = await _prefs();
      await prefs.setString(prefsKey, jsonEncode(config.toJson()));
    } catch (error) {
      debugPrint('RemoteConfigService: gagal menyimpan config ($error)');
    }
  }
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return const <String, dynamic>{};
}

bool _asBool(dynamic value, bool fallback) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.toLowerCase().trim();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }
  return fallback;
}

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

String _asString(dynamic value, String fallback, {bool allowEmpty = false}) {
  if (value is! String) return fallback;
  if (value.isEmpty && !allowEmpty) return fallback;
  return value;
}
