import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'remote_config_service.dart';

/// Injectable config service (overridable in tests).
final remoteConfigServiceProvider = Provider<RemoteConfigService>(
  (ref) => RemoteConfigService(),
);

/// Holds the active [RemoteConfig] for the whole app.
///
/// The initial state is [RemoteConfig.defaultConfig]; [UpdateGate] calls
/// [refresh] once at startup so the persisted config or a newer server config
/// replaces it before the main UI is shown.
class RemoteConfigNotifier extends StateNotifier<RemoteConfig> {
  RemoteConfigNotifier(this._service) : super(RemoteConfig.defaultConfig());

  final RemoteConfigService _service;

  /// Fetches the server config and applies it only when its `configVersion`
  /// is newer than the locally persisted one.
  ///
  /// - server version > local: save + update state
  /// - server version <= local: use local config
  /// - network error/timeout/offline (`null`): never clear state; fall back to
  ///   the persisted local config when it is at least as new as the state
  Future<void> refresh() async {
    try {
      final local = await _service.loadLocalConfig();
      final fetched = await _service.fetchConfig();

      if (fetched == null) {
        if (local.configVersion >= state.configVersion) {
          state = local;
        }
        return;
      }

      if (fetched.configVersion > local.configVersion) {
        await _service.saveConfig(fetched);
        state = fetched;
      } else {
        state = local;
      }
    } catch (error) {
      // Refresh must never break startup or the UI.
      debugPrint('RemoteConfigNotifier: refresh dilewati ($error)');
    }
  }
}

final remoteConfigProvider =
    StateNotifierProvider<RemoteConfigNotifier, RemoteConfig>(
  (ref) => RemoteConfigNotifier(ref.watch(remoteConfigServiceProvider)),
);
