import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether NoteKu can currently reach the configured API server.
enum ServerConnectionStatus {
  /// A config sync/health check is in progress.
  checking,

  /// The last request to the server succeeded.
  connected,

  /// The last request failed (offline, timeout, or server error).
  offline,
}

/// Tracks the server connectivity signal shown across the UI.
///
/// [RemoteConfigNotifier.refresh] marks this state on every config sync; the
/// AI screens also report their request outcome. The badge widget lets the
/// user trigger a fresh check.
class ServerStatusNotifier extends StateNotifier<ServerConnectionStatus> {
  ServerStatusNotifier() : super(ServerConnectionStatus.checking);

  void markChecking() => state = ServerConnectionStatus.checking;

  void markConnected() => state = ServerConnectionStatus.connected;

  void markOffline() => state = ServerConnectionStatus.offline;
}

final serverStatusProvider =
    StateNotifierProvider<ServerStatusNotifier, ServerConnectionStatus>(
  (ref) => ServerStatusNotifier(),
);
