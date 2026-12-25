import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../ai/personal_memory.dart';
import '../database/secure_boxes.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/habit_repository.dart';
import '../services/home_widget_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../utils/new_id.dart';
import '../utils/priority_algorithm.dart';
import '../utils/sync_clock.dart';
import '../utils/task_options.dart';

/// Kho dữ liệu trên máy (Hive) - nguồn dữ liệu chính của ứng dụng, hoạt động
/// hoàn toàn không cần mạng. Việc đồng bộ lên mạng được gắn vào qua
/// [onTaskChanged] và [onTaskDeleted].
class LocalDb {
  static const String _legacyTaskBoxName = 'tasks';
  static const String _guestBoxName = 'tasks_guest';
  static String? _userId;
  static String _taskBoxName = _guestBoxName;
  static String? _wipeOnSwitchUserId;

  /// Gọi sau mỗi thay đổi do người dùng tạo ra trên máy này.
  static void Function(TaskModel task)? onTaskChanged;
  static void Function(
    String id,
    List<String> attachmentStoragePaths,
    DateTime deletedAt,
  )?
  onTaskDeleted;

  /// Tăng lên khi dữ liệu thay đổi từ nơi khác (đồng bộ) để giao diện tải lại.
  static final ValueNotifier<int> externalChanges = ValueNotifier(0);

  static Future<void> init({String? path, String? userId}) async {
    if (path == null) {
      await Hive.initFlutter();
    } else {
      Hive.init(path);
    }

    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(TaskModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(SubTaskAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(TaskHistoryEntryAdapter());
    }

    await SettingsService.init();
    await switchUser(userId);
  }

  static List<TaskModel> getTasksSnapshot() => _taskBox.values.toList();

  static String get _boxName => _taskBoxName;

  static Box<TaskModel> get _taskBox => SecureBoxes.box<TaskModel>(_boxName);

  /// Xoá dữ liệu công việc của [uid] trên máy ngay khi chuyển khỏi tài khoản.
  /// Chỉ dùng khi mọi thay đổi đã được đồng bộ lên mạng.
  static void wipeOnSwitch(String uid) => _wipeOnSwitchUserId = uid;

  static Future<void> switchUser(String? userId) async {
    await SettingsService.switchUser(userId);
    await PersonalMemory.switchUser(userId);
    await HabitRepository.switchUser(
      userId,
      canClaimLegacy: userId != null || SettingsService.guestMode.value,
    );
    if (_userId == userId && SecureBoxes.isOpen(_taskBoxName)) {
      return;
    }

    final previousUserId = _userId;
    final wipePrevious =
        previousUserId != null && previousUserId == _wipeOnSwitchUserId;
    if (SecureBoxes.isOpen(_taskBoxName)) {
      if (wipePrevious) {
        // Tệp đính kèm nằm ngoài box Hive nên phải xóa riêng.
        await AttachmentService.deleteFiles([
          for (final task in _taskBox.values) ...task.attachments,
        ]);
      }
      await SecureBoxes.box<TaskModel>(_taskBoxName).close();
    }
    if (wipePrevious) {
      await Hive.deleteBoxFromDisk(SecureBoxes.encryptedName(_taskBoxName));
      _wipeOnSwitchUserId = null;
    }

    _userId = userId;
    _taskBoxName = 'tasks_${userId ?? 'guest'}';
    if (!SecureBoxes.isOpen(_taskBoxName)) {
      await SecureBoxes.open<TaskModel>(_taskBoxName);
    }

    await _migrateLegacyTasks(userId);
    await _mergeGuestTasks(userId);
  }

  /// Công việc tạo khi chưa đăng nhập được gộp vào tài khoản vừa đăng nhập.
  static Future<void> _mergeGuestTasks(String? userId) async {
    if (userId == null) {
      return;
    }

    final guestBox = await SecureBoxes.open<TaskModel>(_guestBoxName);
    if (guestBox.isEmpty) {
      return;
    }
    for (final task in guestBox.values.toList()) {
      if (_taskBox.containsKey(task.id)) {
        continue;
      }
      final copy = task.copy()
        ..updatedAt = SyncClock.next(task.id, task.updatedAt);
      await _taskBox.put(copy.id, copy);
      onTaskChanged?.call(copy);
    }
    await guestBox.clear();
  }

  static String? get currentUserId => _userId;

  static TaskModel? getTask(String id) => _taskBox.get(id);

  /// Sửa mốc đồng bộ của một việc. Không kích hoạt [onTaskChanged].
  static Future<void> restamp(String id, DateTime updatedAt) async {
    final task = _taskBox.get(id);
    if (task != null) {
      task.updatedAt = updatedAt;
      await _taskBox.put(id, task);
    }
  }

  /// Ghi bản nhận được từ máy khác. Không kích hoạt [onTaskChanged].
  static Future<void> putFromRemote(TaskModel task) async {
    final existing = _taskBox.get(task.id);
    if (task.attachmentMetadataAvailable) {
      task.attachments = await AttachmentService.cacheRemoteFiles(
        taskId: task.id,
        storagePaths: task.attachmentStoragePaths,
        existingPaths: existing?.attachments ?? const <String>[],
        existingStoragePaths:
            existing?.attachmentStoragePaths ?? const <String>[],
      );
      _keepPendingAttachments(from: existing, into: task);
    } else {
      task.attachments = existing?.attachments ?? <String>[];
      task.attachmentStoragePaths =
          existing?.attachmentStoragePaths ?? <String>[];
    }
    task.priorityScore = PriorityAlgorithm.calculatePriority(task);
    await _taskBox.put(task.id, task);
    _publishWidget();
    await NotificationService.scheduleForTask(task);
  }

  /// Bản từ máy khác chưa biết các tệp đang chờ tải lên ở máy này: giữ chúng lại.
  static void _keepPendingAttachments({
    required TaskModel? from,
    required TaskModel into,
  }) {
    if (from == null) {
      return;
    }
    for (var index = 0; index < from.attachments.length; index++) {
      final uploaded =
          index < from.attachmentStoragePaths.length &&
          from.attachmentStoragePaths[index].isNotEmpty;
      final path = from.attachments[index];
      if (!uploaded && path.isNotEmpty && !into.attachments.contains(path)) {
        into.attachments = [...into.attachments, path];
        into.attachmentStoragePaths = [...into.attachmentStoragePaths, ''];
      }
    }
  }

  /// Gắn đường dẫn trên máy chủ cho các tệp vừa tải xong. [uploaded] là đường
  /// dẫn trên máy -> trên máy chủ. Không kích hoạt [onTaskChanged].
  static Future<TaskModel?> attachUploadedFiles(
    String id,
    Map<String, String> uploaded,
  ) async {
    final task = _taskBox.get(id);
    if (task == null) {
      return null;
    }
    task.attachmentStoragePaths = [
      for (var index = 0; index < task.attachments.length; index++)
        uploaded[task.attachments[index]] ??
            (index < task.attachmentStoragePaths.length
                ? task.attachmentStoragePaths[index]
                : ''),
    ];
    // Máy khác chỉ nhận bản có mốc mới hơn, nên gắn tệp cũng là một thay đổi.
    task.updatedAt = SyncClock.next(id, task.updatedAt);
    await _taskBox.put(id, task);
    return task;
  }

  /// Xóa theo yêu cầu từ máy khác. Không kích hoạt [onTaskDeleted].
  static Future<void> deleteFromRemote(String id) async {
    final existing = _taskBox.get(id);
    if (existing == null) {
      return;
    }
    await _taskBox.delete(id);
    _publishWidget();
    await NotificationService.cancelForTask(id);
    await AttachmentService.deleteFiles(existing.attachments);
  }

  static void notifyExternalChange() => externalChanges.value++;

  /// Đẩy bản chụp mới xuống widget màn hình chính. Không chờ kết quả.
  static void _publishWidget() {
    unawaited(HomeWidgetService.requestRefresh());
  }

  static Future<void> _saveChanged(TaskModel task) async {
    task.updatedAt = SyncClock.next(task.id, task.updatedAt);
    await _taskBox.put(task.id, task);
    _publishWidget();
    onTaskChanged?.call(task);
  }

  static Future<void> _migrateLegacyTasks(String? userId) async {
    if (userId == null) {
      return;
    }

    final legacyBox = SecureBoxes.isOpen(_legacyTaskBoxName)
        ? SecureBoxes.box<TaskModel>(_legacyTaskBoxName)
        : await SecureBoxes.open<TaskModel>(_legacyTaskBoxName);
    if (legacyBox.isEmpty || _taskBox.isNotEmpty) {
      return;
    }

    for (final task in legacyBox.values) {
      await _taskBox.put(task.id, task);
    }
    await legacyBox.clear();
  }

  static List<TaskModel> getAllTasks() {
    final tasks = _taskBox.values.toList();
    tasks.sort((a, b) {
      final byPriority = b.priorityScore.compareTo(a.priorityScore);
      if (byPriority != 0) {
        return byPriority;
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return tasks;
  }

  static Future<List<TaskModel>> refreshPriorities() async {
    final tasks = _taskBox.values.toList();
    for (final task in tasks) {
      final newScore = PriorityAlgorithm.calculatePriority(task);
      if (task.priorityScore != newScore) {
        task.priorityScore = newScore;
        await task.save();
      }
    }
    return getAllTasks();
  }

  static Future<TaskModel> createTask({
    required String title,
    DateTime? dueDate,
    String categoryId = 'work',
    int priorityLevel = 1,
    int recurrenceType = 0,
    String note = '',
    List<SubTask> subtasks = const [],
    List<String> attachments = const [],
    String historyDescription = 'Tạo công việc',
    bool? useAlarm,
    DateTime? endAt,
    String? id,
  }) async {
    final now = DateTime.now();
    final task = TaskModel(
      id: id ?? '${newId()}',
      title: title.trim(),
      createdAt: now,
      dueDate: dueDate,
      endAt: dueDate == null ? null : endAt,
      isCompleted: false,
      categoryId: categoryId,
      priorityLevel: priorityLevel,
      recurrenceType: recurrenceType,
      note: note.trim(),
      subtasks: subtasks.map((subtask) => subtask.copy()).toList(),
      attachments: List.of(attachments),
      attachmentStoragePaths: List<String>.filled(attachments.length, ''),
      history: [TaskHistoryEntry(at: now, description: historyDescription)],
      useAlarm: useAlarm,
    );

    task.priorityScore = PriorityAlgorithm.calculatePriority(task);

    await _saveChanged(task);
    await NotificationService.scheduleForTask(task);
    return task;
  }

  static Future<void> updateTask({
    required String id,
    String? title,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? endAt,
    bool clearEndAt = false,
    bool? isCompleted,
    String? categoryId,
    int? priorityLevel,
    int? recurrenceType,
    String? note,
    List<SubTask>? subtasks,
    List<String>? attachments,
    bool? useAlarm,
    bool resetUseAlarm = false,
  }) async {
    final task = _taskBox.get(id);
    if (task == null) {
      return;
    }

    final changes = <String>[];

    if (title != null && title.trim() != task.title) {
      task.title = title.trim();
      changes.add('tiêu đề');
    }
    final oldDueDate = task.dueDate;
    final newDueDate = clearDueDate ? null : (dueDate ?? task.dueDate);
    if (newDueDate != task.dueDate) {
      task.dueDate = newDueDate;
      changes.add(newDueDate == null ? 'bỏ hạn chót' : 'hạn chót');
    }
    // Chỉ đổi giờ bắt đầu: giờ kết thúc dời theo để giữ nguyên thời lượng.
    final newEndAt = clearEndAt || newDueDate == null
        ? null
        : (endAt ?? shiftedEnd(oldDueDate, task.endAt, newDueDate));
    if (newEndAt != task.endAt) {
      task.endAt = newEndAt;
      changes.add('giờ kết thúc');
    }
    if (isCompleted != null && isCompleted != task.isCompleted) {
      task.isCompleted = isCompleted;
      task.completedAt = isCompleted ? DateTime.now() : null;
      changes.add(isCompleted ? 'đánh dấu hoàn thành' : 'bỏ hoàn thành');
    }
    if (categoryId != null && categoryId != task.categoryId) {
      task.categoryId = categoryId;
      changes.add('danh mục');
    }
    if (priorityLevel != null && priorityLevel != task.priorityLevel) {
      task.priorityLevel = priorityLevel;
      changes.add('mức ưu tiên');
    }
    if (recurrenceType != null && recurrenceType != task.recurrenceType) {
      task.recurrenceType = recurrenceType;
      changes.add('lặp lại');
    }
    if (note != null && note.trim() != task.note) {
      task.note = note.trim();
      changes.add('ghi chú');
    }
    if (subtasks != null && !_sameSubtasks(subtasks, task.subtasks)) {
      task.subtasks = subtasks.map((subtask) => subtask.copy()).toList();
      changes.add('việc con');
    }
    if (attachments != null && !_sameList(attachments, task.attachments)) {
      final storagePathByLocalPath = <String, String>{};
      for (var index = 0; index < task.attachments.length; index++) {
        if (index < task.attachmentStoragePaths.length &&
            task.attachmentStoragePaths[index].isNotEmpty) {
          storagePathByLocalPath[task.attachments[index]] =
              task.attachmentStoragePaths[index];
        }
      }
      task.attachments = List.of(attachments);
      task.attachmentStoragePaths = [
        for (final path in attachments) storagePathByLocalPath[path] ?? '',
      ];
      changes.add('tệp đính kèm');
    }

    final newUseAlarm = resetUseAlarm ? null : (useAlarm ?? task.useAlarm);
    if (newUseAlarm != task.useAlarm) {
      task.useAlarm = newUseAlarm;
      changes.add('kiểu nhắc');
    }

    if (changes.isEmpty) {
      return;
    }

    _addHistory(task, 'Sửa ${changes.join(', ')}');
    task.priorityScore = PriorityAlgorithm.calculatePriority(task);

    await _saveChanged(task);
    await NotificationService.scheduleForTask(task);
  }

  /// Giờ kết thúc mới khi giờ bắt đầu đổi từ [oldStart] sang [newStart].
  static DateTime? shiftedEnd(
    DateTime? oldStart,
    DateTime? oldEnd,
    DateTime newStart,
  ) {
    if (oldStart == null || oldEnd == null || !oldEnd.isAfter(oldStart)) {
      return null;
    }
    return newStart.add(oldEnd.difference(oldStart));
  }

  static Future<void> toggleCompleted(String id) async {
    final task = _taskBox.get(id);
    if (task == null) {
      return;
    }

    task.isCompleted = !task.isCompleted;
    task.completedAt = task.isCompleted ? DateTime.now() : null;
    _addHistory(
      task,
      task.isCompleted ? 'Đánh dấu hoàn thành' : 'Bỏ hoàn thành',
    );

    if (task.isCompleted && task.nextTaskId == null) {
      final recurrence = recurrenceFor(task.recurrenceType);
      final nextDueDate = nextOccurrence(
        task.dueDate,
        recurrence,
        after: DateTime.now(),
      );
      if (nextDueDate != null) {
        final nextTask = await createTask(
          title: task.title,
          dueDate: nextDueDate,
          categoryId: task.categoryId,
          priorityLevel: task.priorityLevel,
          recurrenceType: task.recurrenceType,
          note: task.note,
          subtasks: task.subtasks
              .map((subtask) => SubTask(title: subtask.title))
              .toList(),
          historyDescription: 'Tạo từ lần lặp trước',
          useAlarm: task.useAlarm,
          endAt: shiftedEnd(task.dueDate, task.endAt, nextDueDate),
          id: nextOccurrenceId(task.id, nextDueDate),
        );
        task.nextTaskId = nextTask.id;
      }
    } else if (!task.isCompleted && task.nextTaskId != null) {
      // Bỏ hoàn thành: thu hồi lần lặp kế tiếp nếu người dùng chưa làm gì với nó,
      // tránh tạo trùng khi đánh dấu hoàn thành lại.
      final nextTask = _taskBox.get(task.nextTaskId);
      if (nextTask == null || !nextTask.isCompleted) {
        await deleteTask(task.nextTaskId!);
        task.nextTaskId = null;
      }
    }

    task.priorityScore = PriorityAlgorithm.calculatePriority(task);
    await _saveChanged(task);
    await NotificationService.scheduleForTask(task);
  }

  /// Mã của lần lặp kế tiếp, suy ra từ lần trước và ngày hẹn. Hai máy cùng hoàn
  /// thành một việc khi mất mạng sẽ tạo ra cùng một bản ghi thay vì hai.
  static String nextOccurrenceId(String previousId, DateTime dueDate) {
    final series = previousId.split('-r').first;
    return '$series-r${dueDate.millisecondsSinceEpoch ~/ 60000}';
  }

  static const _maxHistoryEntries = 50;

  static void _addHistory(TaskModel task, String description) {
    task.history = [
      ...task.history,
      TaskHistoryEntry(at: DateTime.now(), description: description),
    ];
    if (task.history.length > _maxHistoryEntries) {
      task.history = task.history.sublist(
        task.history.length - _maxHistoryEntries,
      );
    }
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  static bool _sameSubtasks(List<SubTask> a, List<SubTask> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].title != b[i].title || a[i].isDone != b[i].isDone) {
        return false;
      }
    }
    return true;
  }

  static Future<void> deleteTask(String id) async {
    final task = _taskBox.get(id);
    await _taskBox.delete(id);
    _publishWidget();
    await NotificationService.cancelForTask(id);
    if (task != null) {
      onTaskDeleted?.call(
        id,
        List.of(task.attachmentStoragePaths),
        SyncClock.next(id, task.updatedAt ?? task.createdAt),
      );
    }
  }

  /// Hoàn tác xóa. Lệnh xóa đã dọn tệp trên máy chủ, nên tệp còn trên máy phải
  /// được tải lại.
  static Future<void> restoreTask(TaskModel task) async {
    task.attachmentStoragePaths = [
      for (var index = 0; index < task.attachments.length; index++)
        File(task.attachments[index]).existsSync() ||
                index >= task.attachmentStoragePaths.length
            ? ''
            : task.attachmentStoragePaths[index],
    ];
    await _saveChanged(task);
    await NotificationService.scheduleForTask(task);
  }

  static Future<void> clearTasks() async {
    final attachments = <String>[];
    for (final task in _taskBox.values) {
      await NotificationService.cancelForTask(task.id);
      attachments.addAll(task.attachments);
    }
    await _taskBox.clear();
    _publishWidget();
    await AttachmentService.deleteFiles(attachments);
  }
}
