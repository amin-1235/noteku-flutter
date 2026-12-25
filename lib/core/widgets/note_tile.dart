import 'package:flutter/material.dart';

import '../../shared/models/note.dart';
import '../constants/app_colors.dart';
import '../utils/date_formatter.dart';

/// Actions offered by the three-dot menu on a [NoteTile].
enum NoteTileAction { view, edit, delete }

/// Reusable note row: category chip, relative date and a 3-dot menu.
class NoteTile extends StatelessWidget {
  const NoteTile({
    super.key,
    required this.note,
    this.onTap,
    this.onView,
    this.onEdit,
    this.onDelete,
  });

  final Note note;
  final VoidCallback? onTap;
  final VoidCallback? onView;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasCourse = note.courseName != null && note.courseName!.trim().isNotEmpty;
    final category = hasCourse ? note.courseName!.trim() : 'Umum';
    final color = hasCourse
        ? AppColors.fromHex(note.courseColor ?? '', fallback: AppColors.primary)
        : theme.colorScheme.onSurfaceVariant;
    final preview = note.content.replaceAll(RegExp(r'\s+'), ' ').trim();
    final radius = BorderRadius.circular(20);

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? onView,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.06) : AppColors.lavender,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.soft(color, alpha: isDark ? 0.22 : 0.13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.description_rounded,
                  size: 21,
                  color: hasCourse ? color : theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        height: 1.3,
                      ),
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.soft(color, alpha: isDark ? 0.22 : 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: hasCourse
                                    ? (isDark ? Color.lerp(color, Colors.white, 0.35) : color)
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            DateFormatter.formatRelative(note.updatedAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<NoteTileAction>(
                tooltip: 'Opsi catatan',
                padding: EdgeInsets.zero,
                iconSize: 20,
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                onSelected: (action) {
                  switch (action) {
                    case NoteTileAction.view:
                      (onView ?? onTap)?.call();
                    case NoteTileAction.edit:
                      onEdit?.call();
                    case NoteTileAction.delete:
                      onDelete?.call();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: NoteTileAction.view,
                    child: _MenuRow(icon: Icons.visibility_outlined, label: 'Lihat'),
                  ),
                  PopupMenuItem(
                    value: NoteTileAction.edit,
                    enabled: onEdit != null,
                    child: const _MenuRow(icon: Icons.edit_outlined, label: 'Edit'),
                  ),
                  PopupMenuItem(
                    value: NoteTileAction.delete,
                    enabled: onDelete != null,
                    child: const _MenuRow(
                      icon: Icons.delete_outline_rounded,
                      label: 'Hapus',
                      color: AppColors.red,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurface;
    return Row(
      children: [
        Icon(icon, size: 19, color: tint),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: tint, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
