import 'dart:async';

import 'package:flutter/material.dart';

import '../database/local_db.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/schedule_action_runner.dart';
import '../utils/quick_schedule_command.dart';
import '../utils/task_options.dart';

class QuickSchedulePanel extends StatefulWidget {
  const QuickSchedulePanel({
    required this.tasks,
    required this.onChanged,
    super.key,
  });

  final List<TaskModel> tasks;
  final Future<void> Function() onChanged;

  @override
  State<QuickSchedulePanel> createState() => _QuickSchedulePanelState();
}

class _QuickSchedulePanelState extends State<QuickSchedulePanel> {
  final _controller = TextEditingController();
  bool _isWorking = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} lúc $hour:$minute';
  }

  Future<void> _runCommand() async {
    if (_isWorking) {
      return;
    }
    final command = QuickScheduleCommandParser.parse(
      _controller.text,
      widget.tasks,
    );
    if (!command.isValid) {
      _showMessage(command.error ?? 'Lệnh chưa được hỗ trợ.');
      return;
    }

    setState(() => _isWorking = true);
    try {
      if (command.action == QuickScheduleAction.add) {
        await _confirmAdd(command);
      } else {
        final task = await _chooseTask(command.candidates);
        if (task != null) {
          await _confirmTaskAction(command, task);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isWorking = false);
      }
    }
  }

  Future<void> _confirmAdd(QuickScheduleCommand command) async {
    final title = command.title!;
    final deadline = command.dueDate;
    final confirmed = await _confirm(
      title: 'Thêm công việc?',
      details: deadline == null
          ? title
          : [
              title,
              if (command.dueDates.isEmpty)
                'Hạn chót: ${_formatDate(deadline)}'
              else
                for (final day in command.dueDates) '• ${_formatDate(day)}',
              if (command.recurrence != TaskRecurrence.none)
                'Lặp ${command.recurrence.label.toLowerCase()}',
              ?command.warning,
            ].join('\n'),
      confirmLabel: 'Thêm',
    );
    if (!confirmed || !mounted) {
      return;
    }

    final ids = await ScheduleActionRunner.addTasks(
      title: title,
      dueDate: deadline,
      endAt: command.endAt,
      dueDates: command.dueDates,
      recurrence: command.recurrence,
    );
    await _finish(
      ids.length > 1
          ? 'Đã thêm ${ids.length} việc “$title”'
          : 'Đã thêm “$title”',
    );
  }

  Future<TaskModel?> _chooseTask(List<TaskModel> candidates) async {
    if (candidates.length == 1) {
      return candidates.single;
    }
    return showDialog<TaskModel>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Chọn công việc'),
        children: [
          for (final task in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(task),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(task.title),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmTaskAction(
    QuickScheduleCommand command,
    TaskModel task,
  ) async {
    final isMove = command.action == QuickScheduleAction.move;
    final confirmed = await _confirm(
      title: isMove ? 'Dời lịch công việc?' : 'Hủy công việc?',
      details: isMove
          ? '${task.title}\n${task.dueDate == null ? 'Chưa có hạn chót' : _formatDate(task.dueDate!)}'
                ' → ${_formatDate(command.dueDate!)}'
          : 'Xóa “${task.title}” khỏi danh sách công việc?',
      confirmLabel: isMove ? 'Dời lịch' : 'Hủy công việc',
      destructive: !isMove,
    );
    if (!confirmed || !mounted) {
      return;
    }

    if (isMove) {
      await LocalDb.updateTask(
        id: task.id,
        dueDate: command.dueDate,
        endAt: command.endAt,
      );
      await _finish('Đã dời “${task.title}”');
    } else {
      final deletedTask = task.copy();
      await LocalDb.deleteTask(task.id);
      _controller.clear();
      await widget.onChanged();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).clearSnackBars();
      final snackBar = ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã hủy “${task.title}”'),
          persist: false,
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () async {
              deletedTask.attachmentStoragePaths = List<String>.filled(
                deletedTask.attachments.length,
                '',
              );
              await LocalDb.restoreTask(deletedTask);
              await widget.onChanged();
            },
          ),
        ),
      );
      unawaited(
        snackBar.closed.then((reason) {
          if (reason != SnackBarClosedReason.action) {
            return AttachmentService.deleteFiles(deletedTask.attachments);
          }
        }),
      );
    }
  }

  Future<bool> _confirm({
    required String title,
    required String details,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(details),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Xem lại'),
              ),
              FilledButton(
                style: destructive
                    ? FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                      )
                    : null,
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _finish(String message) async {
    _controller.clear();
    await widget.onChanged();
    if (mounted) {
      _showMessage(message);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.edit_calendar_outlined, color: Color(0xFF176B87)),
                SizedBox(width: 8),
                Text(
                  'Thay đổi nhanh lịch trình',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _controller,
              enabled: !_isWorking,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _runCommand(),
              decoration: InputDecoration(
                hintText: 'Thêm…, Dời … sang…, Hủy…',
                filled: true,
                fillColor: const Color(0xFFF5F7F8),
                suffixIcon: IconButton(
                  tooltip: 'Xem trước lệnh',
                  onPressed: _isWorking ? null : _runCommand,
                  icon: _isWorking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward_rounded),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
