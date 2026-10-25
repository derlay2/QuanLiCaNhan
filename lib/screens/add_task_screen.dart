import 'dart:io';

import 'package:flutter/material.dart';

import '../database/local_db.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/settings_service.dart';
import '../utils/task_options.dart';
import '../utils/voice_task_parser.dart';
import '../widgets/hold_to_talk_button.dart';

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
    final task = widget.task;
    if (task != null) {
      _titleController.text = task.title;
      _dueDate = task.dueDate;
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
        _dueDate = parsed.dueDate;
      }
    }
    if (force || !_priorityManual) {
      _priority = parsed.priority ?? (force ? _priority : TaskPriority.medium);
    }
    if (force || !_alarmManual) {
      _useAlarm = parsed.useAlarm ?? (force ? _useAlarm : null);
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
      _dueDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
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
    });
  }

  Future<void> _addAttachments({required bool imagesOnly}) async {
    try {
      final paths = await AttachmentService.pickAndStore(
        imagesOnly: imagesOnly,
      );
      if (!mounted || paths.isEmpty) {
        return;
      }
      setState(() {
        _attachments.addAll(paths);
        _addedAttachments.addAll(paths);
      });
    } catch (_) {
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
      await LocalDb.createTask(
        title: title,
        dueDate: _dueDate,
        categoryId: _categoryId,
        priorityLevel: _priority.index,
        recurrenceType: _recurrence.index,
        note: _noteController.text,
        subtasks: _subtasks,
        attachments: _attachments,
        useAlarm: _useAlarm,
      );
    }

    _saved = true;
    await AttachmentService.deleteFiles(_removedAttachments);

    if (!mounted) {
      return;
    }

    Navigator.of(context).pop();
  }

  String _formatDate(DateTime dateTime) {
    final d = dateTime.day.toString().padLeft(2, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final y = dateTime.year.toString();
    return '$d/$m/$y';
  }

  String _formatDueDate(DateTime dateTime) {
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '${_formatDate(dateTime)} $hour:$minute';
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
                    setState(() => _categoryId = value);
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
              if (_dueDate != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _dueDate = null;
                      _dueManual = true;
                    }),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Bỏ hạn chót'),
                  ),
                ),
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
                _buildHistory(widget.task!),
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
        _DetectionChip(
          icon: Icons.event_rounded,
          label: _formatDueDate(detected.dueDate!),
        ),
      if (detected.priority != null)
        _DetectionChip(
          icon: Icons.bolt_rounded,
          label:
              'Ưu tiên ${detected.priority!.label}'
              '${detected.priorityInferred ? ' (hạn gần)' : ''}',
          color: detected.priority!.color,
        ),
      if (detected.dueDate != null || detected.useAlarm != null)
        _DetectionChip(
          icon: (detected.useAlarm ?? _effectiveAlarm)
              ? Icons.alarm_rounded
              : Icons.notifications_none_rounded,
          label: (detected.useAlarm ?? _effectiveAlarm)
              ? 'Báo thức'
              : 'Thông báo',
        ),
      if (detected.recurrence != null)
        _DetectionChip(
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
        Text(
          _subtasks.isEmpty
              ? 'Việc con'
              : 'Việc con ($done/${_subtasks.length})',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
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
                    onPressed: () => setState(() => _subtasks.removeAt(i)),
                  ),
                  onChanged: (value) =>
                      setState(() => _subtasks[i].isDone = value ?? false),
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

  Widget _buildHistory(TaskModel task) {
    final entries = task.history.reversed.toList();
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: ExpansionTile(
        leading: const Icon(Icons.history_rounded),
        title: const Text(
          'Lịch sử chỉnh sửa',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: task.completedAt == null
            ? null
            : Text('Hoàn thành lúc ${_formatDueDate(task.completedAt!)}'),
        children: entries
            .map(
              (entry) => ListTile(
                dense: true,
                title: Text(entry.description),
                subtitle: Text(_formatDueDate(entry.at)),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _DetectionChip extends StatelessWidget {
  const _DetectionChip({
    required this.icon,
    required this.label,
    this.color = const Color(0xFF176B87),
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
