import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../shared/models/course.dart';
import '../../../shared/models/reminder.dart';
import '../../../shared/providers/app_providers.dart';
import '../data/reminder_dao.dart';

/// Study reminder list: create daily or day-specific reminders, toggle them
/// on/off, and keep local notifications in sync with the database.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  Future<void> _refresh() async {
    ref.invalidate(remindersProvider);
    ref.invalidate(dashboardStatsProvider);
    await ref.read(remindersProvider.future);
  }

  Future<void> _openForm({Reminder? reminder}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReminderFormSheet(reminder: reminder),
    );
    if (saved == true && mounted) {
      final notificationsEnabled =
          ref.read(appSettingsProvider).notificationsEnabled;
      if (notificationsEnabled) {
        await ReminderNotificationService.instance.requestPermission();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reminder == null
                ? 'Pengingat belajar berhasil dibuat'
                : 'Pengingat belajar berhasil diperbarui',
          ),
        ),
      );
    }
  }

  Future<void> _toggle(Reminder reminder, bool value) async {
    if (reminder.id == null) return;
    final nextAt = value
        ? ReminderSchedule.nextOccurrence(reminder.jadwal, reminder.jam)
        : null;
    final updated = reminder.copyWith(
      aktif: value,
      nextAt: nextAt,
      clearNextAt: !value && reminder.nextAt != null,
    );

    try {
      await ref.read(reminderDaoProvider).update(updated);
      final notificationsEnabled =
          ref.read(appSettingsProvider).notificationsEnabled;
      if (value && notificationsEnabled) {
        await ReminderNotificationService.instance.requestPermission();
      }
      if (notificationsEnabled) {
        await ReminderNotificationService.instance.syncReminder(updated);
      } else {
        await ReminderNotificationService.instance.cancelReminder(updated.id!);
      }
      refreshAfterReminderChange(ref);
      if (!mounted) return;
      if (value && !notificationsEnabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Pengingat aktif, tetapi notifikasi sedang dimatikan di '
              'Pengaturan.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ref.invalidate(remindersProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memperbarui pengingat: $error')),
      );
    }
  }

  Future<void> _delete(Reminder reminder) async {
    if (reminder.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus pengingat?'),
        content: Text(
          'Pengingat “${reminder.title}” beserta jadwal notifikasinya akan '
          'dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ReminderNotificationService.instance.cancelReminder(reminder.id!);
      await ref.read(reminderDaoProvider).delete(reminder.id!);
      refreshAfterReminderChange(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengingat dihapus')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus pengingat: $error')),
      );
    }
  }

  Future<void> _enableNotifications() async {
    final granted =
        await ReminderNotificationService.instance.requestPermission();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Izin notifikasi ditolak. Aktifkan lewat pengaturan aplikasi jika '
            'ingin pengingat muncul.',
          ),
        ),
      );
      return;
    }
    await ref.read(appSettingsProvider.notifier).setNotificationsEnabled(true);
    final active = await ref.read(reminderDaoProvider).getActive();
    await ReminderNotificationService.instance.rescheduleAll(active);
    ref.invalidate(remindersProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Notifikasi pengingat diaktifkan')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notificationsEnabled =
        ref.watch(appSettingsProvider.select((s) => s.notificationsEnabled));
    final remindersAsync = ref.watch(remindersProvider);
    final reminders = remindersAsync.valueOrNull ?? const <Reminder>[];
    final activeCount = reminders.where((r) => r.aktif).length;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Pengingat Belajar'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Tambah Pengingat'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
            children: [
              Text(
                remindersAsync.hasValue
                    ? '$activeCount pengingat aktif dari ${reminders.length} '
                        'pengingat'
                    : 'Atur jadwal belajar agar konsisten setiap hari',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!notificationsEnabled) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.orange.withValues(
                      alpha: theme.brightness == Brightness.dark ? 0.18 : 0.1,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.orange.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.notifications_off_outlined,
                        color: AppColors.orange,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notifikasi sedang dimatikan',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Pengingat tersimpan, tetapi tidak akan muncul '
                              'sampai notifikasi diaktifkan.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: _enableNotifications,
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Aktifkan Notifikasi'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (remindersAsync.isLoading && !remindersAsync.hasValue)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (remindersAsync.hasError && !remindersAsync.hasValue)
                _ReminderMessage(
                  icon: Icons.cloud_off_rounded,
                  title: 'Gagal memuat pengingat',
                  message: '${remindersAsync.error}',
                  actionLabel: 'Coba Lagi',
                  onAction: () => ref.invalidate(remindersProvider),
                )
              else if (reminders.isEmpty)
                _ReminderMessage(
                  icon: Icons.alarm_add_rounded,
                  title: 'Belum ada pengingat',
                  message:
                      'Buat pengingat harian atau pilih hari tertentu, '
                      'misalnya Sen–Rab–Jum pukul 19.00, agar jadwal belajar '
                      'tetap terjaga.',
                  actionLabel: 'Tambah Pengingat',
                  onAction: () => _openForm(),
                )
              else
                for (var i = 0; i < reminders.length; i++) ...[
                  _ReminderCard(
                    reminder: reminders[i],
                    onToggle: (value) => _toggle(reminders[i], value),
                    onEdit: () => _openForm(reminder: reminders[i]),
                    onDelete: () => _delete(reminders[i]),
                  ),
                  if (i != reminders.length - 1) const SizedBox(height: 12),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.reminder,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final Reminder reminder;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = reminder.courseColor != null
        ? AppColors.fromHex(reminder.courseColor!)
        : AppColors.primary;
    final active = reminder.aktif;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: active
              ? accent.withValues(alpha: isDark ? 0.4 : 0.24)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.lavender),
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: (active ? accent : theme.colorScheme.onSurfaceVariant)
                      .withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  active
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_paused_rounded,
                  color: active ? accent : theme.colorScheme.onSurfaceVariant,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${ReminderSchedule.labelFor(reminder.jadwal)} • '
                      '${reminder.jam}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (reminder.courseName != null) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          reminder.courseName!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Switch(
                value: active,
                onChanged: onToggle,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const SizedBox(width: 2),
              Icon(
                Icons.event_available_rounded,
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  active
                      ? 'Berikutnya: ${DateFormatter.formatNext(reminder.nextAt)}'
                      : 'Dinonaktifkan sementara',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Ubah'),
              ),
              TextButton(
                onPressed: onDelete,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.red,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Hapus'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReminderMessage extends StatelessWidget {
  const _ReminderMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.lavender,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _ReminderFormSheet extends ConsumerStatefulWidget {
  const _ReminderFormSheet({this.reminder});

  final Reminder? reminder;

  @override
  ConsumerState<_ReminderFormSheet> createState() => _ReminderFormSheetState();
}

class _ReminderFormSheetState extends ConsumerState<_ReminderFormSheet> {
  late final TextEditingController _titleController;
  late int _courseValue;
  late bool _isDaily;
  late Set<int> _days;
  late TimeOfDay _time;
  String? _titleError;
  String? _scheduleError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.reminder;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _courseValue = existing?.courseId ?? 0;
    _isDaily = existing?.isDaily ?? true;
    _days = existing != null && !existing.isDaily
        ? existing.weekdays.toSet()
        : <int>{};
    final parsed = ReminderSchedule.parseTime(existing?.jam ?? '19:00');
    _time = TimeOfDay(hour: parsed[0], minute: parsed[1]);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String get _jadwal => _isDaily
      ? ReminderSchedule.daily
      : ReminderSchedule.encodeWeekdays(_days);

  bool _isPresetSelected(String value) {
    if (value == ReminderSchedule.daily) return _isDaily;
    return !_isDaily && _jadwal == value;
  }

  void _selectPreset(String value) {
    setState(() {
      _scheduleError = null;
      if (value == ReminderSchedule.daily) {
        _isDaily = true;
      } else {
        _isDaily = false;
        _days = ReminderSchedule.weekdaysOf(value).toSet();
      }
    });
  }

  void _toggleDay(int day) {
    setState(() {
      _scheduleError = null;
      _isDaily = false;
      if (_days.contains(day)) {
        _days.remove(day);
      } else {
        _days.add(day);
      }
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Pilih Jam Pengingat',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _time = picked);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    final jadwal = _jadwal;

    setState(() {
      _titleError = title.isEmpty ? 'Nama pengingat wajib diisi' : null;
      _scheduleError = !_isDaily && _days.isEmpty
          ? 'Pilih minimal satu hari untuk pengingat ini'
          : null;
    });
    if (title.isEmpty || (!_isDaily && _days.isEmpty)) return;

    setState(() => _saving = true);
    final jam = ReminderSchedule.formatTime(_time.hour, _time.minute);
    final nextAt = ReminderSchedule.nextOccurrence(jadwal, jam);
    final courseId = _courseValue == 0 ? null : _courseValue;
    final dao = ref.read(reminderDaoProvider);
    final existing = widget.reminder;

    try {
      int id;
      if (existing == null) {
        id = await dao.insert(
          Reminder(
            title: title,
            courseId: courseId,
            jadwal: jadwal,
            jam: jam,
            aktif: true,
            nextAt: nextAt,
          ),
        );
      } else {
        final updated = Reminder(
          id: existing.id,
          title: title,
          courseId: courseId,
          jadwal: jadwal,
          jam: jam,
          aktif: existing.aktif,
          nextAt: existing.aktif ? nextAt : null,
        );
        await dao.update(updated);
        id = existing.id!;
      }

      final saved = await dao.getById(id);
      if (saved != null) {
        if (ref.read(appSettingsProvider).notificationsEnabled) {
          await ReminderNotificationService.instance.syncReminder(saved);
        } else {
          await ReminderNotificationService.instance.cancelReminder(id);
        }
      }
      refreshAfterReminderChange(ref);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan pengingat: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final contentBottom = (bottomInset > safeBottom ? bottomInset : safeBottom) + 20;
    final courses = ref.watch(coursesProvider).valueOrNull ?? const <Course>[];
    final validCourse =
        courses.any((c) => c.id == _courseValue) ? _courseValue : 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, contentBottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.reminder == null
                  ? 'Tambah Pengingat'
                  : 'Ubah Pengingat',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'NoteKu akan mengirim notifikasi lokal sesuai jadwal di bawah.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              autofocus: widget.reminder == null,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: 'Nama Pengingat',
                hintText: 'Contoh: Review materi Basis Data',
                prefixIcon: const Icon(Icons.edit_note_rounded),
                errorText: _titleError,
                counterText: '',
              ),
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
            ),
            const SizedBox(height: 14),
            Material(
              color: theme.colorScheme.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _pickTime,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Jam Pengingat',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ReminderSchedule.formatTime(
                                _time.hour,
                                _time.minute,
                              ),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'Ubah',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('Jadwal', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in ReminderSchedule.presets.entries)
                  ChoiceChip(
                    label: Text(preset.key),
                    selected: _isPresetSelected(preset.value),
                    onSelected: (_) => _selectPreset(preset.value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Atau pilih hari sendiri',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 8,
              children: [
                for (var day = 1; day <= 7; day++)
                  FilterChip(
                    label: Text(
                      ReminderSchedule.dayNames[day - 1].substring(0, 3),
                    ),
                    selected: !_isDaily && _days.contains(day),
                    onSelected: (_) => _toggleDay(day),
                  ),
              ],
            ),
            if (_scheduleError != null) ...[
              const SizedBox(height: 8),
              Text(
                _scheduleError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: validCourse,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Mata Kuliah (opsional)',
                prefixIcon: Icon(Icons.menu_book_rounded),
              ),
              items: [
                const DropdownMenuItem<int>(
                  value: 0,
                  child: Text('Umum (tanpa mata kuliah)'),
                ),
                ...courses.map(
                  (course) => DropdownMenuItem<int>(
                    value: course.id!,
                    child: Text(course.nama, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _courseValue = value ?? 0),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Pengingat memakai zona waktu WIB (Asia/Jakarta) dan '
                    'berjalan tanpa internet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : const Icon(Icons.alarm_on_rounded),
                label: Text(_saving ? 'Menyimpan...' : 'Simpan Pengingat'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
