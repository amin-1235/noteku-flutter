import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/remote_config_provider.dart';
import '../config/server_status.dart';
import '../constants/app_colors.dart';

/// Pill-shaped connection signal: "Server terhubung", "Server offline", or
/// "Menghubungkan...". Tap to re-run the config/health sync.
class ServerStatusBadge extends ConsumerWidget {
  const ServerStatusBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final status = ref.watch(serverStatusProvider);

    final (IconData icon, String label, Color color) = switch (status) {
      ServerConnectionStatus.checking => (
          Icons.sync_rounded,
          'Menghubungkan...',
          AppColors.orange,
        ),
      ServerConnectionStatus.connected => (
          Icons.cloud_done_rounded,
          'Server terhubung',
          AppColors.green,
        ),
      ServerConnectionStatus.offline => (
          Icons.cloud_off_rounded,
          'Server offline',
          AppColors.red,
        ),
    };

    return Tooltip(
      message: 'Status koneksi server. Ketuk untuk memeriksa ulang.',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => ref.read(remoteConfigProvider.notifier).refresh(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.11),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: color.withValues(alpha: isDark ? 0.4 : 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color:
                        isDark ? color : Color.lerp(color, Colors.black, 0.2),
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
