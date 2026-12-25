import 'dart:async';

import '../utils/app_log.dart';
import '../utils/sync_clock.dart';

enum SyncStatus {
  /// Chưa đăng nhập: chỉ lưu trên máy.
  localOnly,

  /// Đang chờ mạng hoặc còn thay đổi chưa gửi lên.
  pending,
  synced,
  error,
}

/// Máy chủ từ chối ghi. Có thể vì bản gửi lên cũ hơn, cũng có thể vì không có
/// quyền hoặc giờ máy sai; [CollectionSync] phải đọc lại máy chủ để phân biệt.
class RemoteWriteDenied implements Exception {
  const RemoteWriteDenied([this.message = '']);

  final String message;

  @override
  String toString() => 'RemoteWriteDenied: $message';
}

typedef RemoteData = Map<String, dynamic>;

/// Một lần cập nhật từ máy chủ hoặc bộ nhớ đệm của nó.
class RemoteSnapshot {
  const RemoteSnapshot({
    required this.changes,
    required this.docs,
    this.isFromCache = false,
    this.hasPendingWrites = false,
  });

  final Map<String, RemoteData> changes;
  final Map<String, RemoteData> docs;
  final bool isFromCache;
  final bool hasPendingWrites;
}

/// Phần của máy chủ mà [CollectionSync] cần. Tách riêng để kiểm thử được kịch
/// bản nhiều máy mà không cần Firebase.
abstract class RemoteCollection {
  Stream<RemoteSnapshot> watch(String userId);

  /// Hoàn thành khi máy chủ xác nhận. Ném [RemoteWriteDenied] khi bị từ chối.
  Future<void> set(String userId, String id, RemoteData data);

  /// Đọc thẳng từ máy chủ, không dùng bộ nhớ đệm.
  Future<RemoteData?> get(String userId, String id);
}

/// Kết quả tải tệp của một bản ghi: bản đã gắn đường dẫn mới (nếu có) và lỗi.
class FileUploadResult<T> {
  const FileUploadResult({this.updated, this.error});

  final T? updated;
  final Object? error;
}

/// Đồng bộ một loại dữ liệu giữa Hive và một collection trên máy chủ.
class CollectionSync<T> {
  CollectionSync({
    required this.name,
    required this.remote,
    required this.currentUserId,
    required this.allLocal,
    required this.getLocal,
    required this.idOf,
    required this.updatedAtOf,
    required this.toMap,
    required this.fromMap,
    required this.dateFrom,
    required this.putFromRemote,
    required this.deleteFromRemote,
    required this.notifyChanged,
    required this.onStatusChanged,
    this.restampLocal,
    this.hasPendingFiles,
    this.uploadFiles,
    this.deleteFile,
  });

  final String name;
  final RemoteCollection remote;
  final String? Function() currentUserId;
  final List<T> Function() allLocal;
  final T? Function(String id) getLocal;
  final String Function(T item) idOf;
  final DateTime Function(T item) updatedAtOf;
  final RemoteData Function(T item) toMap;
  final T Function(String id, RemoteData data) fromMap;
  final DateTime? Function(Object? value) dateFrom;
  final Future<void> Function(T item) putFromRemote;
  final Future<void> Function(String id) deleteFromRemote;
  final void Function() notifyChanged;
  final void Function() onStatusChanged;

  /// Đổi `updatedAt` của bản trên máy, không gửi lại lần nữa.
  final Future<void> Function(String id, DateTime updatedAt)? restampLocal;

  /// Tệp đính kèm, chỉ công việc mới có.
  final bool Function(T item)? hasPendingFiles;
  final Future<FileUploadResult<T>> Function(String id, String userId)?
  uploadFiles;
  final Future<void> Function(String path)? deleteFile;

  StreamSubscription<RemoteSnapshot>? _subscription;
  String? _userId;
  bool _reconciled = false;
  bool _remoteBusy = true;
  String? _streamError;
  Future<void> _snapshotQueue = Future.value();

  /// Số lần ghi chưa được máy chủ xác nhận, theo từng bản ghi.
  final Map<String, int> _unsent = {};

  /// Bản ghi đã thử gửi nhưng thất bại. Còn mục nào ở đây thì dữ liệu trên máy
  /// chưa được coi là đã đồng bộ, dù máy chủ vẫn gửi thay đổi khác về.
  final Map<String, String> _failures = {};

  /// Lệnh xóa chưa gửi được. Bản ghi không còn trên máy nên phải nhớ riêng.
  final Map<String, ({DateTime deletedAt, List<String> filePaths})>
  _failedDeletions = {};
  final Set<String> _uploading = {};
  final Map<String, Future<void>> _cleanups = {};

  SyncStatus status = SyncStatus.localOnly;

  String? get lastError => _failures.values.lastOrNull ?? _streamError;

  void start(String userId) {
    _userId = userId;
    _refreshStatus();
    _subscription = remote
        .watch(userId)
        .listen(
          (snapshot) => _snapshotQueue = _snapshotQueue.then(
            (_) => _onSnapshot(userId, snapshot),
          ),
          onError: (Object error) {
            _streamError = '$error';
            AppLog.error('Sync.$name', error);
            _refreshStatus();
          },
        );
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _userId = null;
    _reconciled = false;
    _remoteBusy = true;
    _streamError = null;
    _unsent.clear();
    _failures.clear();
    _failedDeletions.clear();
    status = SyncStatus.localOnly;
  }

  Future<void> _onSnapshot(String userId, RemoteSnapshot snapshot) async {
    // Bỏ qua kết quả đến muộn của tài khoản đã đăng xuất.
    if (!_isActive(userId)) {
      return;
    }

    var changed = false;
    for (final MapEntry(key: id, value: data) in snapshot.changes.entries) {
      try {
        changed |= await _applyRemote(id, data);
      } catch (error, stackTrace) {
        AppLog.error('Sync.$name.apply', error, stackTrace);
        _failures[id] = '$error';
      }
      if (!_isActive(userId)) {
        return;
      }
    }

    // Lần đầu nhận dữ liệu thật từ máy chủ: gửi lên những gì máy này có mà
    // máy chủ chưa có hoặc cũ hơn. Không làm với dữ liệu từ bộ nhớ đệm vì nó
    // có thể thiếu thay đổi mới trên máy chủ.
    if (!snapshot.isFromCache && !_reconciled) {
      _reconciled = true;
      for (final item in allLocal()) {
        final remoteUpdated = dateFrom(snapshot.docs[idOf(item)]?['updatedAt']);
        if (remoteUpdated == null ||
            _isNewer(updatedAtOf(item), remoteUpdated) ||
            (hasPendingFiles?.call(item) ?? false)) {
          unawaited(push(item));
        }
      }
    }

    if (changed) {
      notifyChanged();
    }
    _streamError = null;
    _remoteBusy = snapshot.isFromCache || snapshot.hasPendingWrites;
    _refreshStatus();
  }

  bool _isActive(String userId) =>
      userId == _userId && currentUserId() == userId;

  /// Máy chủ chỉ lưu tới mili giây, nên so ở cùng độ chính xác.
  static bool _isNewer(DateTime a, DateTime b) => _rank(a) > _rank(b);

  /// Mốc ở tương lai xa là do đồng hồ từng bị đặt sai: coi như cũ nhất, để bản
  /// đúng giờ của máy khác thay được nó.
  static int _rank(DateTime value) =>
      value.isAfter(DateTime.now().add(SyncClock.maxTrustedSkew))
      ? 0
      : value.millisecondsSinceEpoch;

  /// Áp dụng một bản ghi từ máy chủ vào máy nếu nó mới hơn. Trả về `true` khi
  /// dữ liệu trên máy thay đổi.
  Future<bool> _applyRemote(String id, RemoteData data) async {
    final remoteUpdated = dateFrom(data['updatedAt']) ?? DateTime(1970);
    final local = getLocal(id);
    if (local != null && !_isNewer(remoteUpdated, updatedAtOf(local))) {
      return false;
    }

    if (data['deleted'] == true) {
      if (local == null) {
        return false;
      }
      // Máy đã ra lệnh xóa chịu trách nhiệm dọn tệp trên máy chủ.
      await deleteFromRemote(id);
      return true;
    }

    await putFromRemote(fromMap(id, data));
    return true;
  }

  /// Gửi lại những gì từng thất bại, ví dụ sau khi người dùng chỉnh lại giờ máy.
  Future<void> retryFailed() async {
    final deletions = Map.of(_failedDeletions);
    for (final id in _failures.keys.toList()) {
      final item = getLocal(id);
      final deletion = deletions[id];
      if (item != null) {
        await push(item);
      } else if (deletion != null) {
        await pushDeletion(
          id,
          deletedAt: deletion.deletedAt,
          filePaths: deletion.filePaths,
        );
      }
    }
  }

  /// Gửi bản ghi trước, tệp đính kèm sau: tệp lỗi không được giữ bản ghi lại.
  Future<void> push(T item) async {
    final uid = _userId;
    if (uid == null) {
      return;
    }
    final id = idOf(item);
    await _track(id, () async {
      // Việc vừa được hoàn tác: chờ lệnh dọn tệp cũ xong rồi mới tải lại, để
      // tệp mới không bị xóa nhầm.
      final cleanup = _cleanups[id];
      if (cleanup != null) {
        await cleanup;
      }
      if (await _send(uid, id, updatedAtOf(item), toMap(item))) {
        await _uploadFiles(uid, id);
      }
    });
  }

  /// Ghi "bia mộ" trước để máy khác cũng xóa bản ghi này. Chỉ dọn tệp khi máy
  /// chủ đã nhận lệnh xóa và người dùng chưa hoàn tác.
  Future<void> pushDeletion(
    String id, {
    required DateTime deletedAt,
    List<String> filePaths = const <String>[],
  }) async {
    final uid = _userId;
    if (uid == null) {
      return;
    }
    _failedDeletions[id] = (deletedAt: deletedAt, filePaths: filePaths);
    await _track(id, () async {
      final accepted = await _send(uid, id, deletedAt, {
        'deleted': true,
        'updatedAt': deletedAt.millisecondsSinceEpoch,
      });
      if (accepted) {
        _failedDeletions.remove(id);
      }
      if (accepted && filePaths.isNotEmpty) {
        final cleanup = _deleteFiles(uid, id, filePaths);
        _cleanups[id] = cleanup;
        await cleanup;
        _cleanups.remove(id);
      }
    });
  }

  Future<void> _track(String id, Future<void> Function() action) async {
    final uid = _userId;
    _unsent.update(id, (count) => count + 1, ifAbsent: () => 1);
    _refreshStatus();
    try {
      await action();
    } catch (error, stackTrace) {
      AppLog.error('Sync.$name', error, stackTrace);
      if (uid == _userId) {
        _failures[id] = '$error';
      }
    } finally {
      if (uid == _userId) {
        final left = (_unsent[id] ?? 1) - 1;
        left > 0 ? _unsent[id] = left : _unsent.remove(id);
        _refreshStatus();
      }
    }
  }

  /// Trả về `true` khi máy chủ nhận bản này.
  Future<bool> _send(
    String uid,
    String id,
    DateTime updatedAt,
    RemoteData data,
  ) async {
    try {
      await remote.set(uid, id, data);
      _failures.remove(id);
      return true;
    } on RemoteWriteDenied catch (error) {
      if (!_isActive(uid)) {
        return false;
      }
      // Chỉ là "bản cũ" khi máy chủ thật sự đang giữ bản mới hơn. Các lý do
      // khác (sai quyền, sai kiểu, giờ máy sai) phải báo cho người dùng.
      final current = await remote.get(uid, id);
      final remoteUpdated = dateFrom(current?['updatedAt']);
      if (current != null &&
          remoteUpdated != null &&
          _isNewer(remoteUpdated, updatedAt)) {
        _failures.remove(id);
        _failedDeletions.remove(id);
        if (await _applyRemote(id, current)) {
          notifyChanged();
        }
        return false;
      }
      if (await _resendWithCurrentTime(
        uid,
        id,
        updatedAt,
        remoteUpdated,
        data,
      )) {
        return true;
      }
      AppLog.error('Sync.$name.denied', error);
      _failures[id] =
          'Máy chủ từ chối thay đổi. Hãy kiểm tra ngày giờ trên máy.';
      return false;
    }
  }

  /// Bản ghi mang mốc tương lai vì đồng hồ từng chạy nhanh. Nếu giờ máy nay đã
  /// sớm hơn mốc đó thì đóng lại mốc theo giờ hiện tại rồi gửi lần nữa.
  Future<bool> _resendWithCurrentTime(
    String uid,
    String id,
    DateTime rejected,
    DateTime? onServer,
    RemoteData data,
  ) async {
    final corrected = SyncClock.reissue(id, onServer);
    if (!corrected.isBefore(rejected)) {
      return false;
    }
    try {
      await remote.set(uid, id, {
        ...data,
        'updatedAt': corrected.millisecondsSinceEpoch,
      });
    } on RemoteWriteDenied {
      return false;
    }
    _failures.remove(id);
    // Người dùng có thể đã sửa tiếp trong lúc gửi: bản đó tự có mốc mới.
    final local = getLocal(id);
    if (_isActive(uid) && local != null && updatedAtOf(local) == rejected) {
      await restampLocal?.call(id, corrected);
    }
    return true;
  }

  Future<void> _uploadFiles(String uid, String id) async {
    final upload = uploadFiles;
    if (upload == null || !_uploading.add(id)) {
      return;
    }
    try {
      while (_isActive(uid)) {
        final item = getLocal(id);
        if (item == null || !(hasPendingFiles?.call(item) ?? false)) {
          return;
        }
        final result = await upload(id, uid);
        final updated = result.updated;
        if (updated != null) {
          await _send(uid, id, updatedAtOf(updated), toMap(updated));
        }
        if (result.error != null) {
          _failures[id] = '${result.error}';
          return;
        }
        if (updated == null) {
          return;
        }
      }
    } finally {
      _uploading.remove(id);
    }
  }

  Future<void> _deleteFiles(String uid, String id, List<String> paths) async {
    for (final path in paths) {
      // Người dùng đã hoàn tác, hoặc đã đổi tài khoản: giữ tệp lại.
      if (path.isEmpty || !_isActive(uid) || getLocal(id) != null) {
        continue;
      }
      try {
        await deleteFile?.call(path);
      } catch (error, stackTrace) {
        // Tệp thừa trên máy chủ chỉ tốn chỗ, không làm sai dữ liệu.
        AppLog.error('Sync.$name.cleanup', error, stackTrace);
      }
    }
  }

  void _refreshStatus() {
    status = _userId == null
        ? SyncStatus.localOnly
        : _failures.isNotEmpty || _streamError != null
        ? SyncStatus.error
        : _unsent.isNotEmpty || _remoteBusy || !_reconciled
        ? SyncStatus.pending
        : SyncStatus.synced;
    onStatusChanged();
  }
}
