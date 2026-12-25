import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';
import 'attachment_service.dart';
import 'collection_sync.dart';

export 'collection_sync.dart' show SyncStatus;

/// `users/{uid}/{name}` trên Firestore.
class _FirestoreCollection implements RemoteCollection {
  const _FirestoreCollection(this.name);

  final String name;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection(name);

  @override
  Stream<RemoteSnapshot> watch(String userId) => _collection(userId)
      .snapshots(includeMetadataChanges: true)
      .map(
        (snapshot) => RemoteSnapshot(
          changes: {
            for (final change in snapshot.docChanges)
              change.doc.id: ?change.doc.data(),
          },
          docs: {for (final doc in snapshot.docs) doc.id: doc.data()},
          isFromCache: snapshot.metadata.isFromCache,
          hasPendingWrites: snapshot.metadata.hasPendingWrites,
        ),
      );

  @override
  Future<void> set(String userId, String id, RemoteData data) async {
    try {
      await _collection(userId).doc(id).set(data);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw RemoteWriteDenied(error.message ?? error.code);
      }
      rethrow;
    }
  }

  @override
  Future<RemoteData?> get(String userId, String id) async {
    final doc = await _collection(
      userId,
    ).doc(id).get(const GetOptions(source: Source.server));
    return doc.data();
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

  static final _tasks = CollectionSync<TaskModel>(
    name: 'tasks',
    remote: const _FirestoreCollection('tasks'),
    currentUserId: () => LocalDb.currentUserId,
    allLocal: LocalDb.getTasksSnapshot,
    getLocal: LocalDb.getTask,
    idOf: (task) => task.id,
    updatedAtOf: (task) => task.updatedAt ?? task.createdAt,
    toMap: taskToMap,
    fromMap: taskFromMap,
    dateFrom: _dateFrom,
    hasPendingFiles: AttachmentService.hasPendingUpload,
    uploadFiles: _uploadTaskFiles,
    deleteFile: AttachmentService.deleteRemoteFile,
    restampLocal: LocalDb.restamp,
    putFromRemote: LocalDb.putFromRemote,
    deleteFromRemote: LocalDb.deleteFromRemote,
    notifyChanged: LocalDb.notifyExternalChange,
    onStatusChanged: _updateStatus,
  );

  static final _expenses = CollectionSync<ExpenseModel>(
    name: 'expenses',
    remote: const _FirestoreCollection('expenses'),
    currentUserId: () => ExpenseDb.currentUserId,
    allLocal: ExpenseDb.getAll,
    getLocal: ExpenseDb.get,
    idOf: (expense) => expense.id,
    updatedAtOf: (expense) => expense.updatedAt ?? expense.createdAt,
    toMap: expenseToMap,
    fromMap: expenseFromMap,
    dateFrom: _dateFrom,
    restampLocal: ExpenseDb.restamp,
    putFromRemote: ExpenseDb.putFromRemote,
    deleteFromRemote: ExpenseDb.deleteFromRemote,
    notifyChanged: ExpenseDb.notifyExternalChange,
    onStatusChanged: _updateStatus,
  );

  /// Tải các tệp chưa có trên máy chủ rồi gắn đường dẫn vào bản mới nhất của
  /// công việc (người dùng có thể đã sửa nó trong lúc chờ tải).
  static Future<FileUploadResult<TaskModel>> _uploadTaskFiles(
    String id,
    String userId,
  ) async {
    final task = LocalDb.getTask(id);
    if (task == null) {
      return const FileUploadResult();
    }
    final result = await AttachmentService.uploadPending(task, userId);
    return FileUploadResult(
      updated: result.uploaded.isEmpty || LocalDb.currentUserId != userId
          ? null
          : await LocalDb.attachUploadedFiles(id, result.uploaded),
      error: result.error,
    );
  }

  static List<CollectionSync<Object?>> get _collections => [_tasks, _expenses];

  static bool _running = false;

  static Future<void> start(String? userId) async {
    await stop();
    if (userId == null) {
      return;
    }

    _running = true;
    LocalDb.onTaskChanged = (task) => unawaited(_tasks.push(task));
    LocalDb.onTaskDeleted = (id, paths, deletedAt) => unawaited(
      _tasks.pushDeletion(id, deletedAt: deletedAt, filePaths: paths),
    );
    ExpenseDb.onChanged = (expense) => unawaited(_expenses.push(expense));
    ExpenseDb.onDeleted = (id, deletedAt) =>
        unawaited(_expenses.pushDeletion(id, deletedAt: deletedAt));
    _tasks.start(userId);
    _expenses.start(userId);
  }

  /// Gọi khi mở lại app: giờ máy hoặc kết nối có thể đã được sửa.
  static Future<void> retryFailed() async {
    await _tasks.retryFailed();
    await _expenses.retryFailed();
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
    // Tệp chưa tải lên chưa có đường dẫn; máy khác không dùng được mục trống.
    'attachmentStoragePaths': [
      for (final path in task.attachmentStoragePaths)
        if (path.isNotEmpty) path,
    ],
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
