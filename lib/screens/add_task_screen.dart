import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../ai/routine_engine.dart';
import '../ai/personal_memory.dart';
import '../ai/task_categorizer.dart';
import '../database/local_db.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/settings_service.dart';
import '../utils/task_options.dart';
import '../utils/voice_task_parser.dart';
import '../widgets/detection_chip.dart';
import '../widgets/hold_to_talk_button.dart';
import '../widgets/task_breakdown_sheet.dart';
import '../widgets/task_history_card.dart';
import '../utils/app_log.dart';
import '../widgets/undo_bar.dart';

class AddTaskScreen extends StatefulWidget {
  const AddTaskScreen({this.task, super.key});

  final TaskModel? task;

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  final _subtaskController = TextEditingController();
  List<SubTask> _subtasks = [];
  List<String> _attachments = [];
  // Tệp mới chọn trong phiên này (xóa nếu thoát mà không lưu) và tệp bị gỡ
  // (chỉ xóa khỏi máy sau khi lưu thành công).
  final Set<String> _addedAttachments = {};
  final Set<String> _removedAttachments = {};
  bool _saved = false;
  DateTime? _dueDate;
  DateTime? _endAt;

  /// Giờ kết thúc đang lấy từ câu nhập, nên đổi theo câu.
  bool _endFromText = false;
  List<Routine> _routines = const [];
  String _categoryId = 'work';
  TaskPriority _priority = TaskPriority.medium;
  TaskRecurrence _recurrence = TaskRecurrence.none;
  bool _isSaving = false;

  /// `true`: báo thức, `false`: thông báo, `null`: theo cài đặt chung.
  bool? _useAlarm;

  // Kết quả tự nhận diện từ nội dung công việc. Trường nào người dùng đã tự
  // chỉnh thì không bị ghi đè nữa.
  ParsedVoiceTask? _detected;
  bool _dueManual = false;
  bool _priorityManual = false;
  bool _alarmManual = false;
  bool _recurrenceManual = false;
  bool _categoryManual = false;

  /// Người dùng tự chọn danh mục trong lần mở màn hình này.
  bool _categoryPicked = false;
  bool _detectionApplied = false;

  bool get _isEditing => widget.task != null;

  bool get _effectiveAlarm =>
      _useAlarm ?? SettingsService.isAlarmPriority(_priority.index);

  bool get _hasPendingDetection =>
      _detected != null &&
      ((_detected!.dueDate != null && _dueManual) ||
          (_detected!.priority != null && _priorityManual) ||
          (_detected!.useAlarm != null && _alarmManual) ||
          (_detected!.recurrence != null && _recurrenceManual));

  @override
  void initState() {
    super.initState();
    _routines = RoutineEngine.learn(LocalDb.getTasksSnapshot(), DateTime.now());
    final task = widget.task;
    if (task != null) {
      _titleController.text = task.title;
      _dueDate = task.dueDate;
      _endAt = task.endAt;
      _categoryId = task.categoryId;
      _priority = priorityFor(task.priorityLevel);
      _recurrence = recurrenceFor(task.recurrenceType);
      _noteController.text = task.note;
      _subtasks = task.subtasks.map((subtask) => subtask.copy()).toList();
      _attachments = List.of(task.attachments);
      _useAlarm = task.useAlarm;
      // Khi sửa, giữ nguyên các giá trị đã lưu; gợi ý chỉ áp dụng khi bấm.
      _dueManual = true;
      _priorityManual = true;
      _alarmManual = true;
      _recurrenceManual = true;
      _categoryManual = true;
    }
  }

  void _onTitleChanged(String text) {
    final parsed = VoiceTaskParser.parse(text);
    setState(() {
      _detected = parsed.hasSuggestions ? parsed : null;
      _applyDetection(parsed, force: false);
    });
  }

  /// Điền các trường từ kết quả nhận diện. Trường người dùng đã tự chỉnh chỉ
  /// bị thay khi [force] (bấm "Áp dụng").
  void _applyDetection(ParsedVoiceTask parsed, {required bool force}) {
    if (force || !_dueManual) {
      if (force && parsed.dueDate == null) {
        // Giữ hạn chót hiện có khi câu không nói tới thời gian.
      } else {
        final oldDue = _dueDate;
        _dueDate = parsed.dueDate;
        if (parsed.endAt != null || _endFromText) {
          _endAt = parsed.endAt;
          _endFromText = parsed.endAt != null;
        } else {
          _endAt = _dueDate == null
              ? null
              : LocalDb.shiftedEnd(oldDue, _endAt, _dueDate!);
        }
      }
    }
    if (force || !_priorityManual) {
      _priority = parsed.priority ?? (force ? _priority : TaskPriority.medium);
    }
    if (force || !_alarmManual) {
      _useAlarm = parsed.useAlarm ?? (force ? _useAlarm : null);
    }
    if (force || !_categoryManual) {
      _categoryId =
          TaskCategorizer.suggest(parsed.title) ??
          (force ? _categoryId : 'work');
    }
    if (force || !_recurrenceManual) {
      _recurrence =
          parsed.recurrence ?? (force ? _recurrence : TaskRecurrence.none);
    }
    if (force) {
      _detectionApplied = true;
      _dueManual = false;
      _priorityManual = false;
      _alarmManual = false;
      _recurrenceManual = false;
      _categoryManual = false;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _subtaskController.dispose();
    if (!_saved) {
      AttachmentService.deleteFiles(_addedAttachments);
    }
    super.dispose();
  }

  /// Hiện câu đang nói trong ô nhập; tên công việc được làm gọn khi lưu.
  void _onVoiceText(String text) {
    _titleController.text = text;
    _titleController.selection = TextSelection.fromPosition(
      TextPosition(offset: text.length),
    );
    _onTitleChanged(text);
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !mounted) {
      return;
    }

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _dueDate == null
          ? const TimeOfDay(hour: 23, minute: 59)
          : TimeOfDay.fromDateTime(_dueDate!),
    );
    if (pickedTime == null || !mounted) {
      return;
    }

    setState(() {
      _dueManual = true;
      final oldDue = _dueDate;
      final newDue = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      _dueDate = newDue;
      _endAt = LocalDb.shiftedEnd(oldDue, _endAt, newDue);
    });
  }

  void _addSubtask() {
    final title = _subtaskController.text.trim();
    if (title.isEmpty) {
      return;
    }
    setState(() {
      _subtasks.add(SubTask(title: title));
      _subtaskController.clear();
      _removedSubtask = null;
    });
  }

  /// Việc con vừa xóa và chỗ cũ của nó, để lấy lại khi bấm nhầm.
  ({SubTask task, int index})? _removedSubtask;

  void _removeSubtask(int index) => setState(
    () => _removedSubtask = (task: _subtasks.removeAt(index), index: index),
  );

  void _undoRemoveSubtask() {
    final removed = _removedSubtask;
    if (removed == null) {
      return;
    }
    setState(() {
      _subtasks.insert(min(removed.index, _subtasks.length), removed.task);
      _removedSubtask = null;
    });
  }

  /// Nhờ AI trên máy chia việc thành các bước, người dùng chọn rồi mới thêm.
  Future<void> _breakDown() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Hãy nhập tên công việc trước')),
        );
      return;
    }
    // Không thì đóng bảng xong bàn phím lại bật lên, che mất các việc con.
    FocusManager.instance.primaryFocus?.unfocus();
    final steps = await showTaskBreakdown(
      context,
      title: title,
      note: _noteController.text,
    );
    if (steps != null && mounted) {
      setState(
        () => _subtasks.addAll([for (final s in steps) SubTask(title: s)]),
      );
    }
  }

  Future<void> _addAttachments({required bool imagesOnly}) async {
    try {
      final picked = await AttachmentService.pickAndStore(
        imagesOnly: imagesOnly,
      );
      if (!mounted) {
        return;
      }
      if (picked.tooLarge.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Không đính kèm được tệp lớn hơn 25 MB: '
              '${picked.tooLarge.join(', ')}',
            ),
          ),
        );
      }
      setState(() {
        _attachments.addAll(picked.paths);
        _addedAttachments.addAll(picked.paths);
      });
    } catch (error, stackTrace) {
      AppLog.error('add_task_screen', error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Không thể đính kèm tệp')));
      }
    }
  }

  void _removeAttachment(String path) {
    setState(() {
      _attachments.remove(path);
      if (_addedAttachments.remove(path)) {
        AttachmentService.deleteFiles([path]);
      } else {
        _removedAttachments.add(path);
      }
    });
  }

  void _previewImage(String path) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: InteractiveViewer(child: Image.file(File(path))),
      ),
    );
  }

  /// "Tập gym thứ 2, 4, 6" tạo mỗi ngày một việc, trừ khi người dùng đã tự
  /// chọn lại hạn chót.
  List<DateTime?> get _dueDatesToCreate {
    final days = _detected?.dueDates ?? const <DateTime>[];
    return _isEditing || _dueManual || days.isEmpty ? [_dueDate] : days;
  }

  Future<void> _saveTask() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final detected = _detected;
    final title = detected != null && (!_isEditing || _detectionApplied)
        ? detected.title
        : _titleController.text;

    if (_isEditing) {
      await LocalDb.updateTask(
        id: widget.task!.id,
        title: title,
        dueDate: _dueDate,
        clearDueDate: _dueDate == null,
        endAt: _endAt,
        clearEndAt: _endAt == null,
        categoryId: _categoryId,
        priorityLevel: _priority.index,
        recurrenceType: _recurrence.index,
        note: _noteController.text,
        subtasks: _subtasks,
        attachments: _attachments,
        useAlarm: _useAlarm,
        resetUseAlarm: _useAlarm == null,
      );
    } else {
      for (final dueDate in _dueDatesToCreate) {
        await LocalDb.createTask(
          title: title,
          dueDate: dueDate,
          endAt: dueDate == null
              ? null
              : LocalDb.shiftedEnd(_dueDate, _endAt, dueDate),
          categoryId: _categoryId,
          priorityLevel: _priority.index,
          recurrenceType: _recurrence.index,
          note: _noteController.text,
          subtasks: _subtasks,
          // Mỗi tệp trên máy chỉ thuộc về một việc.
          attachments: dueDate == _dueDate ? _attachments : const [],
          useAlarm: _useAlarm,
        );
      }
    }

    _saved = true;
    if (_categoryPicked) {
      await PersonalMemory.learn(
        PersonalMemory.taskHead,
        title,
        _categoryId,
        corrected: TaskCategorizer.suggest(title) != _categoryId,
      );
    }
    await AttachmentService.deleteFiles(_removedAttachments);

    if (!mounted) {
      return;
    }

    Navigator.of(context).pop();
  }

  String _formatDueDate(DateTime dateTime) => formatTaskDateTime(dateTime);

  /// Chọn giờ kết thúc trong cùng ngày với hạn chót (giờ bắt đầu).
  Future<void> _pickEndTime() async {
    final start = _dueDate;
    if (start == null) {
      return;
    }
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _endAt == null
          ? TimeOfDay.fromDateTime(start.add(const Duration(hours: 1)))
          : TimeOfDay.fromDateTime(_endAt!),
    );
    if (pickedTime == null || !mounted) {
      return;
    }
    final end = DateTime(
      start.year,
      start.month,
      start.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    if (!end.isAfter(start)) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Giờ kết thúc phải sau giờ bắt đầu.')),
        );
      return;
    }
    setState(() {
      _endAt = end;
      _endFromText = false;
    });
  }

  /// Gợi ý khung giờ theo thói quen học được, và cảnh báo nếu trùng việc khác.
  List<Widget> _routineHints() {
    final day = _dueDate;
    final title = _titleController.text.trim();
    final widgets = <Widget>[];
    if (day == null) {
      return widgets;
    }
    final routine = title.isEmpty
        ? null
        : RoutineEngine.routineFor(title, day, _routines);
    if (routine != null) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              const Icon(Icons.auto_awesome_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Thói quen ${routine.cadenceLabel}: ${routine.timeLabel}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: () => _applyRoutine(routine, day),
                child: const Text('Áp dụng'),
              ),
            ],
          ),
        ),
      );
    }
    final clashes = _clashes();
    if (clashes.isNotEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Trùng khung giờ với: ${clashes.map((t) => '“${t.title}”').join(', ')}. '
            'Nên bỏ hoặc dời một trong hai.',
            style: TextStyle(fontSize: 12, color: Colors.red.shade700),
          ),
        ),
      );
    }
    return widgets;
  }

  void _applyRoutine(Routine routine, DateTime day) {
    setState(() {
      _dueManual = true;
      _dueDate = DateTime(
        day.year,
        day.month,
        day.day,
        routine.startMinute ~/ 60,
        routine.startMinute % 60,
      );
      _endAt = DateTime(
        day.year,
        day.month,
        day.day,
        routine.endMinute ~/ 60,
        routine.endMinute % 60,
      );
    });
  }

  /// Việc khác (không phải chính việc đang sửa) trùng khung giờ đang chọn.
  List<TaskModel> _clashes() {
    final start = _dueDate;
    final end = _endAt;
    if (start == null || end == null) {
      return const [];
    }
    return RoutineEngine.overlapping(
      start,
      end,
      LocalDb.getTasksSnapshot(),
    ).where((t) => !_isEditing || t.id != widget.task!.id).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F8),
        title: Text(_isEditing ? 'Sửa công việc' : 'Thêm công việc'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                _isEditing
                    ? 'Cập nhật công việc của bạn'
                    : 'Việc gì cần được hoàn thành?',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Ghi lại để đầu óc nhẹ hơn và bạn tập trung hơn.',
                style: TextStyle(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: 'Nội dung công việc',
                  hintText: 'Ví dụ: Báo cáo trong 3 tiếng nữa',
                  alignLabelWithHint: true,
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.edit_note_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                maxLines: 3,
                maxLength: 200,
                textInputAction: TextInputAction.done,
                onChanged: _onTitleChanged,
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) {
                    return 'Vui lòng nhập nội dung công việc';
                  }
                  return null;
                },
              ),
              if (_detected != null) _buildDetection(_detected!),
              const SizedBox(height: 12),
              HoldToTalkButton(
                idleLabel: 'Nhấn giữ để nói, thả ra để nhập',
                onPartial: _onVoiceText,
                onFinished: _onVoiceText,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: 'Ghi chú chi tiết',
                  hintText: 'Thêm mô tả, liên kết, ý tưởng...',
                  alignLabelWithHint: true,
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.notes_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                minLines: 2,
                maxLines: 8,
                maxLength: 2000,
              ),
              const SizedBox(height: 16),
              const Text(
                'Danh mục',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('category-$_categoryId'),
                initialValue: _categoryId,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: Icon(categoryFor(_categoryId).icon),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: taskCategories
                    .map(
                      (category) => DropdownMenuItem(
                        value: category.id,
                        child: Row(
                          children: [
                            Icon(category.icon, color: category.color),
                            const SizedBox(width: 10),
                            Text(category.label),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _categoryId = value;
                      _categoryManual = true;
                      _categoryPicked = true;
                    });
                  }
                },
              ),
              const SizedBox(height: 20),
              const Text(
                'Mức ưu tiên',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<TaskPriority>(
                segments: TaskPriority.values
                    .map(
                      (priority) => ButtonSegment(
                        value: priority,
                        label: Text(priority.label),
                      ),
                    )
                    .toList(),
                selected: {_priority},
                onSelectionChanged: (selection) {
                  setState(() {
                    _priority = selection.first;
                    _priorityManual = true;
                  });
                },
              ),
              const SizedBox(height: 20),
              const Text(
                'Kiểu nhắc khi đến hạn',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.notifications_none_rounded),
                    label: Text('Thông báo'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.alarm_rounded),
                    label: Text('Báo thức'),
                  ),
                ],
                selected: {_effectiveAlarm},
                onSelectionChanged: (selection) {
                  setState(() {
                    _useAlarm = selection.first;
                    _alarmManual = true;
                  });
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _dueDate == null
                      ? 'Cần đặt hạn chót để nhận nhắc nhở'
                      : _effectiveAlarm
                      ? 'Đổ chuông và hiện màn hình báo thức khi đến hạn'
                      : 'Hiện thông báo khi sắp đến hạn và đến hạn',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Lặp lại',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<TaskRecurrence>(
                // Key theo giá trị để ô cập nhật khi được điền tự động.
                key: ValueKey(_recurrence),
                initialValue: _recurrence,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.repeat_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: TaskRecurrence.values
                    .map(
                      (recurrence) => DropdownMenuItem(
                        value: recurrence,
                        child: Text(recurrence.label),
                      ),
                    )
                    .toList(),
                validator: (value) =>
                    value != null &&
                        value != TaskRecurrence.none &&
                        _dueDate == null
                    ? 'Công việc lặp lại cần có hạn chót'
                    : null,
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _recurrence = value;
                      _recurrenceManual = true;
                    });
                  }
                },
              ),
              const SizedBox(height: 24),
              const Text(
                'Thời hạn',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickDueDate,
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  foregroundColor: const Color(0xFF172B35),
                  side: BorderSide(color: Colors.black.withValues(alpha: 0.1)),
                ),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _dueDate == null
                      ? 'Chọn hạn chót (không bắt buộc)'
                      : 'Hạn chót: ${_formatDueDate(_dueDate!)}',
                ),
              ),
              if (_dueDate != null) ...[
                OutlinedButton.icon(
                  onPressed: _pickEndTime,
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    foregroundColor: const Color(0xFF172B35),
                    side: BorderSide(
                      color: Colors.black.withValues(alpha: 0.1),
                    ),
                  ),
                  icon: const Icon(Icons.schedule_rounded),
                  label: Text(
                    _endAt == null
                        ? 'Đặt giờ kết thúc (không bắt buộc)'
                        : 'Kết thúc: ${formatClock(_endAt!.hour * 60 + _endAt!.minute)}',
                  ),
                ),
                ..._routineHints(),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _dueDate = null;
                      _endAt = null;
                      _dueManual = true;
                    }),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Bỏ hạn chót'),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              _buildSubtasks(),
              const SizedBox(height: 24),
              _buildAttachments(),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _isSaving ? null : _saveTask,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF176B87),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(
                  _isSaving
                      ? 'Đang lưu...'
                      : _isEditing
                      ? 'Lưu thay đổi'
                      : 'Lưu công việc',
                ),
              ),
              if (widget.task != null && widget.task!.history.isNotEmpty) ...[
                const SizedBox(height: 24),
                TaskHistoryCard(task: widget.task!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetection(ParsedVoiceTask detected) {
    final chips = <Widget>[
      if (detected.dueDate != null)
        DetectionChip(
          icon: Icons.event_rounded,
          label: _formatDueDate(detected.dueDate!),
        ),
      if (detected.endAt != null)
        DetectionChip(
          icon: Icons.timelapse_rounded,
          label:
              'Đến ${formatClock(detected.endAt!.hour * 60 + detected.endAt!.minute)}',
        ),
      if (_dueDatesToCreate.length > 1)
        DetectionChip(
          icon: Icons.date_range_rounded,
          label:
              'Tạo ${_dueDatesToCreate.length} việc: '
              '${_dueDatesToCreate.map((day) => '${day!.day}/${day.month}').join(', ')}',
        ),
      if (detected.warning != null)
        DetectionChip(
          icon: Icons.warning_amber_rounded,
          label: detected.warning!,
          color: Theme.of(context).colorScheme.error,
        ),
      if (detected.priority != null)
        DetectionChip(
          icon: Icons.bolt_rounded,
          label:
              'Ưu tiên ${detected.priority!.label}'
              '${detected.priorityInferred ? ' (hạn gần)' : ''}',
          color: detected.priority!.color,
        ),
      if (detected.dueDate != null || detected.useAlarm != null)
        DetectionChip(
          icon: (detected.useAlarm ?? _effectiveAlarm)
              ? Icons.alarm_rounded
              : Icons.notifications_none_rounded,
          label: (detected.useAlarm ?? _effectiveAlarm)
              ? 'Báo thức'
              : 'Thông báo',
        ),
      if (detected.recurrence != null)
        DetectionChip(
          icon: Icons.repeat_rounded,
          label: detected.recurrence!.label,
        ),
    ];

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF176B87).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: Color(0xFF176B87),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Tự nhận diện',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF176B87),
                  ),
                ),
              ),
              if (_hasPendingDetection)
                TextButton(
                  onPressed: () =>
                      setState(() => _applyDetection(detected, force: true)),
                  child: const Text('Áp dụng'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Tên công việc: ${detected.title}',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ),
    );
  }

  Widget _buildSubtasks() {
    final done = _subtasks.where((subtask) => subtask.isDone).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _subtasks.isEmpty
                    ? 'Việc con'
                    : 'Việc con ($done/${_subtasks.length})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton.icon(
              onPressed: _breakDown,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text('AI chia nhỏ'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: Column(
            children: [
              for (var i = 0; i < _subtasks.length; i++)
                CheckboxListTile(
                  value: _subtasks[i].isDone,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(
                    _subtasks[i].title,
                    style: TextStyle(
                      decoration: _subtasks[i].isDone
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  secondary: IconButton(
                    tooltip: 'Xóa việc con',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => _removeSubtask(i),
                  ),
                  onChanged: (value) =>
                      setState(() => _subtasks[i].isDone = value ?? false),
                ),
              if (_removedSubtask case final removed?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
                  child: UndoRow(
                    message: 'Đã xóa “${removed.task.title}”',
                    onUndo: _undoRemoveSubtask,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subtaskController,
                        decoration: const InputDecoration(
                          hintText: 'Thêm việc con',
                          border: InputBorder.none,
                        ),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addSubtask(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Thêm việc con',
                      icon: const Icon(Icons.add_rounded),
                      onPressed: _addSubtask,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAttachments() {
    final images = _attachments.where(AttachmentService.isImage).toList();
    final files = _attachments
        .where((path) => !AttachmentService.isImage(path))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Tệp đính kèm',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Thêm hình ảnh',
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: () => _addAttachments(imagesOnly: true),
            ),
            IconButton(
              tooltip: 'Thêm tệp',
              icon: const Icon(Icons.attach_file_rounded),
              onPressed: () => _addAttachments(imagesOnly: false),
            ),
          ],
        ),
        if (_attachments.isEmpty)
          Text(
            'Chưa có tệp nào',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        if (images.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: images.map(_buildImageThumbnail).toList(),
          ),
        for (final path in files)
          Card(
            margin: const EdgeInsets.only(top: 8),
            elevation: 0,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: Text(
                AttachmentService.fileName(path),
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: 'Gỡ tệp',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => _removeAttachment(path),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildImageThumbnail(String path) {
    return Stack(
      children: [
        GestureDetector(
          onTap: () => _previewImage(path),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(path),
              width: 84,
              height: 84,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                width: 84,
                height: 84,
                color: Colors.grey.shade200,
                child: const Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: InkWell(
            onTap: () => _removeAttachment(path),
            child: const CircleAvatar(
              radius: 11,
              backgroundColor: Colors.black54,
              child: Icon(Icons.close, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
