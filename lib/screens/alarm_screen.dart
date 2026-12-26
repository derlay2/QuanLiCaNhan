import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';

import '../ai/personal_memory.dart';
import '../database/local_db.dart';
import '../models/task_model.dart';
import '../services/alarm_service.dart';
import '../utils/task_options.dart';

/// Bảng màu của màn hình báo thức, đổi theo mức ưu tiên của công việc.
class _AlarmPalette {
  const _AlarmPalette({
    required this.background,
    required this.surface,
    required this.accent,
    required this.headline,
  });

  factory _AlarmPalette.of(TaskPriority priority) => switch (priority) {
    TaskPriority.high => const _AlarmPalette(
      background: Color(0xFF3A0F0B),
      surface: Color(0xFF5A1A14),
      accent: Color(0xFFFF6B57),
      headline: 'Việc quan trọng',
    ),
    TaskPriority.medium => const _AlarmPalette(
      background: Color(0xFF3A2606),
      surface: Color(0xFF57390C),
      accent: Color(0xFFFFB23F),
      headline: 'Ưu tiên vừa',
    ),
    TaskPriority.low => const _AlarmPalette(
      background: Color(0xFF0F2530),
      surface: Color(0xFF1B3947),
      accent: Color(0xFF7FB8D0),
      headline: 'Ưu tiên thấp',
    ),
  };

  final Color background;
  final Color surface;
  final Color accent;
  final String headline;
}

/// Màn hình hiện lên khi báo thức của một công việc đang đổ chuông.
class AlarmScreen extends StatefulWidget {
  const AlarmScreen({required this.alarm, super.key});

  final AlarmSettings alarm;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  late final Timer _clock;
  late final StreamSubscription<Set<AlarmSettings>> _ringingSubscription;
  late final AlarmPayload _payload = AlarmPayload.decode(widget.alarm.payload);
  late final TaskModel? _task = _findTask();
  DateTime _now = DateTime.now();
  bool _closing = false;

  TaskPriority get _priority =>
      _task == null ? _payload.priority : priorityFor(_task.priorityLevel);

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _now = DateTime.now());
    });
    // Tự đóng khi báo thức được tắt từ nơi khác (ví dụ nút trên thông báo).
    _ringingSubscription = AlarmService.ringing.listen((alarms) {
      if (!alarms.any((alarm) => alarm.id == widget.alarm.id)) {
        _close();
      }
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _clock.cancel();
    _ringingSubscription.cancel();
    super.dispose();
  }

  TaskModel? _findTask() {
    final taskId = _payload.taskId;
    if (taskId == null) {
      return null;
    }
    return LocalDb.getTasksSnapshot()
        .where((task) => task.id == taskId)
        .firstOrNull;
  }

  void _close() {
    if (_closing || !mounted) {
      return;
    }
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _stop() async {
    await AlarmService.stop(widget.alarm.id);
    _close();
  }

  Future<void> _snooze() async {
    await AlarmService.snooze(widget.alarm);
    _close();
  }

  Future<void> _complete() async {
    await AlarmService.stop(widget.alarm.id);
    final task = _task;
    if (task != null && !task.isCompleted) {
      await LocalDb.toggleCompleted(task.id);
      await PersonalMemory.askMoneyLater(task.id);
    }
    _close();
    // Trang chính vẽ lại và hỏi ghi tiền nếu việc này có tốn tiền.
    LocalDb.notifyExternalChange();
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _formatDateTime(DateTime date) =>
      '${_two(date.hour)}:${_two(date.minute)} '
      '${_two(date.day)}/${_two(date.month)}/${date.year}';

  @override
  Widget build(BuildContext context) {
    final palette = _AlarmPalette.of(_priority);
    final notification = widget.alarm.notificationSettings;
    final task = _task;
    final weekday = _now.weekday == DateTime.sunday
        ? 'Chủ nhật'
        : 'Thứ ${_now.weekday + 1}';

    return PopScope(
      // Không cho thoát bằng nút Back để tránh vô tình bỏ qua báo thức.
      canPop: false,
      child: Scaffold(
        backgroundColor: palette.background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  children: [
                    Center(
                      child: Text(
                        '${_two(_now.hour)}:${_two(_now.minute)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 72,
                          fontWeight: FontWeight.w300,
                        ),
                      ),
                    ),
                    Center(
                      child: Text(
                        '$weekday, ${_two(_now.day)}/${_two(_now.month)}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Center(
                      child: ScaleTransition(
                        scale: Tween(begin: 0.9, end: 1.1).animate(
                          CurvedAnimation(
                            parent: _pulse,
                            curve: Curves.easeInOut,
                          ),
                        ),
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.accent.withValues(alpha: 0.18),
                            border: Border.all(
                              color: palette.accent.withValues(alpha: 0.5),
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.alarm_rounded,
                            size: 60,
                            color: palette.accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: palette.accent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          palette.headline.toUpperCase(),
                          style: TextStyle(
                            color: palette.background,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      task?.title ?? notification.body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildDetails(palette, task),
                  ],
                ),
              ),
              _buildActions(palette, task),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(_AlarmPalette palette, TaskModel? task) {
    if (task == null) {
      return _DetailCard(
        palette: palette,
        children: [
          _DetailRow(
            icon: Icons.info_outline_rounded,
            label: widget.alarm.notificationSettings.title,
            palette: palette,
          ),
        ],
      );
    }

    final category = categoryFor(task.categoryId);
    final recurrence = recurrenceFor(task.recurrenceType);

    return _DetailCard(
      palette: palette,
      children: [
        if (task.dueDate != null)
          _DetailRow(
            icon: Icons.event_rounded,
            label: 'Hạn chót: ${_formatDateTime(task.dueDate!)}',
            palette: palette,
          ),
        _DetailRow(
          icon: category.icon,
          label: category.label,
          palette: palette,
        ),
        _DetailRow(
          icon: Icons.bolt_rounded,
          label: 'Ưu tiên ${_priority.label}',
          palette: palette,
        ),
        if (recurrence != TaskRecurrence.none)
          _DetailRow(
            icon: Icons.repeat_rounded,
            label: recurrence.label,
            palette: palette,
          ),
        if (task.attachments.isNotEmpty)
          _DetailRow(
            icon: Icons.attach_file_rounded,
            label: '${task.attachments.length} tệp đính kèm',
            palette: palette,
          ),
        if (task.note.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            task.note,
            style: const TextStyle(color: Colors.white, height: 1.4),
          ),
        ],
        if (task.subtasks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Việc con (${task.completedSubtaskCount}/${task.subtasks.length})',
            style: TextStyle(
              color: palette.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          for (final subtask in task.subtasks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    subtask.isDone
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: subtask.isDone ? palette.accent : Colors.white54,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subtask.title,
                      style: TextStyle(
                        color: subtask.isDone ? Colors.white54 : Colors.white,
                        decoration: subtask.isDone
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildActions(_AlarmPalette palette, TaskModel? task) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _snooze,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  icon: const Icon(Icons.snooze_rounded),
                  label: Text(
                    'Báo lại ${AlarmService.snoozeDuration.inMinutes} phút',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _stop,
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.accent,
                    foregroundColor: palette.background,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  icon: const Icon(Icons.alarm_off_rounded),
                  label: const Text(
                    'Tắt báo thức',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          if (task != null && !task.isCompleted) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _complete,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Tắt và đánh dấu đã hoàn thành'),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.palette, required this.children});

  final _AlarmPalette palette;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.palette,
  });

  final IconData icon;
  final String label;
  final _AlarmPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: palette.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
