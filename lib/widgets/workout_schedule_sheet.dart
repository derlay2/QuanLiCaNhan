import 'package:flutter/material.dart';

import '../ai/health_coach.dart';
import '../ai/workout_scheduler.dart';
import '../database/local_db.dart';

/// Xem trước các buổi tập trong 7 ngày tới, chọn buổi nào thêm vào công việc.
/// Trả về mã các công việc đã tạo, hoặc `null` nếu người dùng đóng sheet.
Future<List<String>?> showWorkoutScheduleSheet(
  BuildContext context, {
  required HealthPlan plan,
  required int sessionMinutes,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) =>
        _WorkoutScheduleSheet(plan: plan, sessionMinutes: sessionMinutes),
  );
}

class _WorkoutScheduleSheet extends StatefulWidget {
  const _WorkoutScheduleSheet({
    required this.plan,
    required this.sessionMinutes,
  });

  final HealthPlan plan;
  final int sessionMinutes;

  @override
  State<_WorkoutScheduleSheet> createState() => _WorkoutScheduleSheetState();
}

class _WorkoutScheduleSheetState extends State<_WorkoutScheduleSheet> {
  static const _warning = Color(0xFFB26A00);

  TimeOfDay _time = const TimeOfDay(hour: 18, minute: 0);
  bool _isSaving = false;

  /// Chỉ số các buổi được chọn. Buổi trùng việc mặc định không chọn.
  Set<int> _selected = {};
  List<WorkoutSession> _sessions = const [];

  @override
  void initState() {
    super.initState();
    _recalculate();
  }

  /// Tính lại các buổi theo giờ hiện tại và chọn mặc định những buổi không trùng.
  void _recalculate() {
    _sessions = WorkoutScheduler.sessionsFor(
      plan: widget.plan,
      sessionMinutes: widget.sessionMinutes,
      startHour: _time.hour,
      startMinute: _time.minute,
      tasks: LocalDb.getAllTasks(),
    );
    _selected = {
      for (var i = 0; i < _sessions.length; i++)
        if (!_sessions[i].hasConflict && !_sessions[i].alreadyAdded) i,
    };
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _time = picked;
      _recalculate();
    });
  }

  Future<void> _save() async {
    if (_isSaving || _selected.isEmpty) {
      return;
    }
    setState(() => _isSaving = true);
    final chosen = [
      for (var i = 0; i < _sessions.length; i++)
        if (_selected.contains(i)) _sessions[i],
    ];
    final ids = <String>[];
    for (final session in chosen) {
      final task = await LocalDb.createTask(
        title: session.title,
        dueDate: session.start,
        categoryId: 'health',
        historyDescription: 'Tạo từ kế hoạch sức khỏe',
      );
      ids.add(task.id);
    }
    LocalDb.notifyExternalChange();
    if (mounted) {
      Navigator.of(context).pop(ids);
    }
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _timeLabel(DateTime value) =>
      '${_two(value.hour)}:${_two(value.minute)}';

  String _dayLabel(WorkoutSession session) {
    final label = widget.plan.days[session.start.weekday - 1].label;
    return '$label ${_two(session.start.day)}/${_two(session.start.month)}';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    // useSafeArea của bảng trượt chỉ tránh mép trên; SafeArea ở đây chừa đúng
    // chiều cao thanh điều hướng của máy.
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Thêm lịch tập vào công việc',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Các buổi trong 7 ngày tới. Buổi trùng với công việc đã có được '
                'bỏ chọn sẵn; bạn có thể chọn lại nếu vẫn muốn giữ.',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.schedule_rounded, color: Color(0xFF176B87)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Giờ bắt đầu mỗi buổi: ${_time.format(context)} '
                      '(${widget.sessionMinutes} phút)',
                    ),
                  ),
                  TextButton(
                    onPressed: _isSaving ? null : _pickTime,
                    child: const Text('Đổi giờ'),
                  ),
                ],
              ),
              const Divider(height: 16),
              Expanded(
                child: _sessions.isEmpty
                    ? const Center(
                        child: Text(
                          'Không còn buổi tập nào trong 7 ngày tới '
                          '(ngày nghỉ hoặc giờ đã qua).',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        itemCount: _sessions.length,
                        itemBuilder: (context, index) {
                          final session = _sessions[index];
                          return _SessionTile(
                            title:
                                '${_dayLabel(session)} · '
                                '${_timeLabel(session.start)}–'
                                '${_timeLabel(session.end)}',
                            activity: session.activity,
                            warning: _warningFor(session),
                            warningColor: _warning,
                            value: _selected.contains(index),
                            enabled: !session.alreadyAdded && !_isSaving,
                            onChanged: (value) => setState(() {
                              if (value ?? false) {
                                _selected.add(index);
                              } else {
                                _selected.remove(index);
                              }
                            }),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _selected.isEmpty || _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_task_rounded),
                  label: Text('Thêm ${_selected.length} buổi tập'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _warningFor(WorkoutSession session) {
    if (session.alreadyAdded) {
      return 'Đã có trong công việc';
    }
    if (!session.hasConflict) {
      return null;
    }
    final names = session.conflicts
        .map((task) => '“${task.title}” (${_timeLabel(task.dueDate!)})')
        .join(', ');
    return 'Trùng với $names';
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.title,
    required this.activity,
    required this.warning,
    required this.warningColor,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final String activity;
  final String? warning;
  final Color warningColor;
  final bool value;
  final bool enabled;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: value,
      onChanged: enabled ? onChanged : null,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        warning == null ? activity : '$activity\n$warning',
        style: TextStyle(
          color: warning == null ? null : warningColor,
          height: 1.3,
        ),
      ),
      isThreeLine: warning != null,
    );
  }
}
