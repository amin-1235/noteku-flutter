import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'remote_config_service.dart';
import 'server_status.dart';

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
  RemoteConfigNotifier(this._service, {ServerStatusNotifier? serverStatus})
      : _serverStatus = serverStatus,
        super(RemoteConfig.defaultConfig());

  final RemoteConfigService _service;
  final ServerStatusNotifier? _serverStatus;

  /// Fetches the server config and applies it only when its `configVersion`
  /// is newer than the locally persisted one.
  ///
  /// - server version > local: save + update state
  /// - server version <= local: use local config
  /// - network error/timeout/offline (`null`): never clear state; fall back to
  ///   the persisted local config when it is at least as new as the state
  ///
  /// Also updates [serverStatusProvider]: any successful response marks the
  /// server as connected, while a failed fetch marks it offline.
  Future<void> refresh() async {
    _serverStatus?.markChecking();
    try {
      final local = await _service.loadLocalConfig();
      final fetched = await _service.fetchConfig();

      if (fetched == null) {
        _serverStatus?.markOffline();
        if (local.configVersion >= state.configVersion) {
          state = local;
        }
        return;
      }

      _serverStatus?.markConnected();
      if (fetched.configVersion > local.configVersion) {
        await _service.saveConfig(fetched);
        state = fetched;
      } else {
        state = local;
      }
    } catch (error) {
      _serverStatus?.markOffline();
      // Refresh must never break startup or the UI.
      debugPrint('RemoteConfigNotifier: refresh dilewati ($error)');
    }
  }
}

final remoteConfigProvider =
    StateNotifierProvider<RemoteConfigNotifier, RemoteConfig>(
  (ref) => RemoteConfigNotifier(
    ref.watch(remoteConfigServiceProvider),
    serverStatus: ref.watch(serverStatusProvider.notifier),
  ),
);
