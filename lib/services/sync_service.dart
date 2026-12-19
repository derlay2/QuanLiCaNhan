import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';
import 'attachment_service.dart';

enum SyncStatus {
  /// Chưa đăng nhập: chỉ lưu trên máy.
  localOnly,

  /// Đang chờ mạng hoặc còn thay đổi chưa gửi lên.
  pending,
  synced,
  error,
}

/// Đồng bộ một loại dữ liệu giữa Hive và một collection Firestore.
class _CollectionSync<T> {
  _CollectionSync({
    required this.name,
    required this.currentUserId,
    required this.allLocal,
    required this.getLocal,
    required this.idOf,
    required this.updatedAtOf,
    required this.toMap,
    required this.fromMap,
    this.prepareForPush,
    required this.putFromRemote,
    required this.deleteFromRemote,
    required this.notifyChanged,
    required this.onStatusChanged,
  });

  final String name;
  final String? Function() currentUserId;
  final List<T> Function() allLocal;
  final T? Function(String id) getLocal;
  final String Function(T item) idOf;
  final DateTime Function(T item) updatedAtOf;
  final Map<String, dynamic> Function(T item) toMap;
  final T Function(String id, Map<String, dynamic> data) fromMap;
  final Future<void> Function(T item)? prepareForPush;
  final Future<void> Function(T item) putFromRemote;
  final Future<void> Function(String id) deleteFromRemote;
  final void Function() notifyChanged;
  final void Function() onStatusChanged;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  String? _userId;
  bool _reconciled = false;
  SyncStatus status = SyncStatus.localOnly;
  String? lastError;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection(name);

  void start(String userId) {
    _userId = userId;
    _setStatus(SyncStatus.pending);
    _subscription = _collection(userId)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) => _onSnapshot(userId, snapshot),
          onError: _reportError,
        );
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _userId = null;
    _reconciled = false;
    lastError = null;
    status = SyncStatus.localOnly;
  }

  Future<void> _onSnapshot(
    String userId,
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async {
    // Bỏ qua kết quả đến muộn của tài khoản đã đăng xuất.
    if (userId != _userId || currentUserId() != userId) {
      return;
    }

    var changed = false;
    for (final change in snapshot.docChanges) {
      changed |= await _applyRemote(change.doc);
    }

    // Lần đầu nhận dữ liệu thật từ máy chủ: gửi lên những gì máy này có mà
    // máy chủ chưa có hoặc cũ hơn. Không làm với dữ liệu từ bộ nhớ đệm vì nó
    // có thể thiếu thay đổi mới trên máy chủ.
    if (!snapshot.metadata.isFromCache && !_reconciled) {
      _reconciled = true;
      final remote = {for (final doc in snapshot.docs) doc.id: doc.data()};
      for (final item in allLocal()) {
        final remoteData = remote[idOf(item)];
        final remoteUpdated = SyncService._dateFrom(remoteData?['updatedAt']);
        if (remoteData == null || updatedAtOf(item).isAfter(remoteUpdated!)) {
          await push(item);
        }
      }
    }

    if (changed) {
      notifyChanged();
    }

    _setStatus(
      snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites
          ? SyncStatus.pending
          : SyncStatus.synced,
    );
  }

  /// Áp dụng một bản ghi từ Firestore vào máy nếu nó mới hơn. Trả về `true`
  /// khi dữ liệu trên máy thay đổi.
  Future<bool> _applyRemote(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data();
    if (data == null) {
      return false;
    }

    final remoteUpdated =
        SyncService._dateFrom(data['updatedAt']) ?? DateTime(1970);
    final local = getLocal(doc.id);
    if (local != null && !remoteUpdated.isAfter(updatedAtOf(local))) {
      return false;
    }

    if (data['deleted'] == true) {
      if (local == null) {
        return false;
      }
      await AttachmentService.deleteRemoteFiles(
        local is TaskModel ? local.attachmentStoragePaths : const <String>[],
      );
      await deleteFromRemote(doc.id);
      return true;
    }

    await putFromRemote(fromMap(doc.id, data));
    return true;
  }

  Future<void> push(T item) async {
    final uid = _userId;
    if (uid == null) {
      return;
    }
    _setStatus(SyncStatus.pending);
    try {
      await prepareForPush?.call(item);
      await _collection(uid).doc(idOf(item)).set(toMap(item));
    } catch (error) {
      _reportError(error);
    }
  }

  Future<void> pushDeletion(
    String id, {
    List<String> attachmentStoragePaths = const <String>[],
  }) async {
    final uid = _userId;
    if (uid == null) {
      return;
    }
    _setStatus(SyncStatus.pending);
    if (attachmentStoragePaths.isNotEmpty) {
      try {
        await AttachmentService.deleteRemoteFiles(attachmentStoragePaths);
      } catch (error) {
        _reportError(error);
      }
    }
    // Giữ lại "bia mộ" để máy khác cũng xóa bản ghi này.
    try {
      await _collection(uid).doc(id).set({
        'deleted': true,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (error) {
      _reportError(error);
    }
  }

  void _reportError(Object error) {
    lastError = error is FirebaseException
        ? '${error.code}: ${error.message}'
        : '$error';
    debugPrint('Sync error ($name): $lastError');
    _setStatus(SyncStatus.error);
  }

  void _setStatus(SyncStatus value) {
    status = value;
    onStatusChanged();
  }
}

/// Đồng bộ công việc và thu chi giữa Hive (trên máy) và Firestore (theo tài
/// khoản).
///
/// Ứng dụng luôn đọc/ghi Hive nên dùng được khi không có mạng. Firestore giữ
/// hàng đợi ghi của nó trên đĩa và gửi đi khi có mạng. Khi hai máy cùng sửa
/// một bản ghi, bản có `updatedAt` mới hơn được giữ lại.
class SyncService {
  SyncService._();

  static final ValueNotifier<SyncStatus> status = ValueNotifier(
    SyncStatus.localOnly,
  );

  static String? get lastError =>
      _collections.map((c) => c.lastError).nonNulls.firstOrNull;

  static final _tasks = _CollectionSync<TaskModel>(
    name: 'tasks',
    currentUserId: () => LocalDb.currentUserId,
    allLocal: LocalDb.getTasksSnapshot,
    getLocal: LocalDb.getTask,
    idOf: (task) => task.id,
    updatedAtOf: (task) => task.updatedAt ?? task.createdAt,
    toMap: taskToMap,
    fromMap: taskFromMap,
    prepareForPush: (task) async {
      final userId = LocalDb.currentUserId;
      if (userId != null) {
        await AttachmentService.uploadPending(task, userId);
      }
    },
    putFromRemote: LocalDb.putFromRemote,
    deleteFromRemote: LocalDb.deleteFromRemote,
    notifyChanged: LocalDb.notifyExternalChange,
    onStatusChanged: _updateStatus,
  );

  static final _expenses = _CollectionSync<ExpenseModel>(
    name: 'expenses',
    currentUserId: () => ExpenseDb.currentUserId,
    allLocal: ExpenseDb.getAll,
    getLocal: ExpenseDb.get,
    idOf: (expense) => expense.id,
    updatedAtOf: (expense) => expense.updatedAt ?? expense.createdAt,
    toMap: expenseToMap,
    fromMap: expenseFromMap,
    putFromRemote: ExpenseDb.putFromRemote,
    deleteFromRemote: ExpenseDb.deleteFromRemote,
    notifyChanged: ExpenseDb.notifyExternalChange,
    onStatusChanged: _updateStatus,
  );

  static List<_CollectionSync<Object?>> get _collections => [_tasks, _expenses];

  static bool _running = false;

  static Future<void> start(String? userId) async {
    await stop();
    if (userId == null) {
      return;
    }

    _running = true;
    LocalDb.onTaskChanged = (task) => unawaited(_tasks.push(task));
    LocalDb.onTaskDeleted = (id, paths) =>
        unawaited(_tasks.pushDeletion(id, attachmentStoragePaths: paths));
    ExpenseDb.onChanged = (expense) => unawaited(_expenses.push(expense));
    ExpenseDb.onDeleted = (id) => unawaited(_expenses.pushDeletion(id));
    _tasks.start(userId);
    _expenses.start(userId);
  }

  static Future<void> stop() async {
    _running = false;
    LocalDb.onTaskChanged = null;
    LocalDb.onTaskDeleted = null;
    ExpenseDb.onChanged = null;
    ExpenseDb.onDeleted = null;
    await _tasks.stop();
    await _expenses.stop();
    status.value = SyncStatus.localOnly;
  }

  static void _updateStatus() {
    if (!_running) {
      status.value = SyncStatus.localOnly;
      return;
    }
    final statuses = _collections.map((c) => c.status).toSet();
    status.value = statuses.contains(SyncStatus.error)
        ? SyncStatus.error
        : statuses.contains(SyncStatus.pending) ||
              statuses.contains(SyncStatus.localOnly)
        ? SyncStatus.pending
        : SyncStatus.synced;
  }

  static DateTime? _dateFrom(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value)
      : value is Timestamp
      ? value.toDate()
      : null;

  static int? _millis(DateTime? date) => date?.millisecondsSinceEpoch;

  @visibleForTesting
  static Map<String, dynamic> expenseToMap(ExpenseModel expense) => {
    'amount': expense.amount,
    'isIncome': expense.isIncome,
    'categoryId': expense.categoryId,
    'note': expense.note,
    'date': _millis(expense.date),
    'createdAt': _millis(expense.createdAt),
    'updatedAt': _millis(expense.updatedAt ?? expense.createdAt),
    'deleted': false,
  };

  @visibleForTesting
  static ExpenseModel expenseFromMap(String id, Map<String, dynamic> data) {
    return ExpenseModel(
      id: id,
      amount: (data['amount'] as num?)?.toInt() ?? 0,
      isIncome: data['isIncome'] as bool? ?? false,
      categoryId: data['categoryId'] as String? ?? 'other_expense',
      note: data['note'] as String? ?? '',
      date: _dateFrom(data['date']) ?? DateTime.now(),
      createdAt: _dateFrom(data['createdAt']) ?? DateTime.now(),
      updatedAt: _dateFrom(data['updatedAt']),
    );
  }

  @visibleForTesting
  static Map<String, dynamic> taskToMap(TaskModel task) => {
    'title': task.title,
    'createdAt': _millis(task.createdAt),
    'dueDate': _millis(task.dueDate),
    'endAt': _millis(task.endAt),
    'isCompleted': task.isCompleted,
    'categoryId': task.categoryId,
    'priorityLevel': task.priorityLevel,
    'recurrenceType': task.recurrenceType,
    'nextTaskId': task.nextTaskId,
    'completedAt': _millis(task.completedAt),
    'note': task.note,
    'attachmentMetadataVersion': 1,
    'attachmentStoragePaths': task.attachmentStoragePaths,
    'subtasks': [
      for (final subtask in task.subtasks)
        {'title': subtask.title, 'isDone': subtask.isDone},
    ],
    'history': [
      for (final entry in task.history)
        {'at': _millis(entry.at), 'description': entry.description},
    ],
    'useAlarm': task.useAlarm,
    'updatedAt': _millis(task.updatedAt ?? task.createdAt),
    'deleted': false,
  };

  @visibleForTesting
  static TaskModel taskFromMap(String id, Map<String, dynamic> data) {
    return TaskModel(
      id: id,
      title: data['title'] as String? ?? '',
      createdAt: _dateFrom(data['createdAt']) ?? DateTime.now(),
      dueDate: _dateFrom(data['dueDate']),
      endAt: _dateFrom(data['endAt']),
      isCompleted: data['isCompleted'] as bool? ?? false,
      categoryId: data['categoryId'] as String? ?? 'work',
      priorityLevel: data['priorityLevel'] as int? ?? 1,
      recurrenceType: data['recurrenceType'] as int? ?? 0,
      nextTaskId: data['nextTaskId'] as String?,
      completedAt: _dateFrom(data['completedAt']),
      note: data['note'] as String? ?? '',
      attachmentStoragePaths: [
        for (final path
            in (data['attachmentStoragePaths'] as List?) ?? const [])
          if (path is String) path,
      ],
      subtasks: [
        for (final item in (data['subtasks'] as List?) ?? const [])
          SubTask(
            title: (item as Map)['title'] as String? ?? '',
            isDone: item['isDone'] as bool? ?? false,
          ),
      ],
      history: [
        for (final item in (data['history'] as List?) ?? const [])
          TaskHistoryEntry(
            at: _dateFrom((item as Map)['at']) ?? DateTime.now(),
            description: item['description'] as String? ?? '',
          ),
      ],
      useAlarm: data['useAlarm'] as bool?,
      attachmentMetadataAvailable:
          (data['attachmentMetadataVersion'] as num?)?.toInt() == 1 &&
          data['attachmentStoragePaths'] is List,
      updatedAt: _dateFrom(data['updatedAt']),
    );
  }
}
