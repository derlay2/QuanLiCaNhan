import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../models/task_model.dart';
import '../utils/new_id.dart';

/// Tệp vừa chọn: các bản sao đã lưu và tên những tệp bị từ chối vì quá lớn.
class PickedAttachments {
  const PickedAttachments({required this.paths, required this.tooLarge});

  final List<String> paths;
  final List<String> tooLarge;
}

class AttachmentService {
  AttachmentService._();

  /// Khớp giới hạn trong `storage.rules`.
  static const maxBytes = 25 * 1024 * 1024;

  static const _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'heic',
  };

  static bool isImage(String path) {
    final dot = path.lastIndexOf('.');
    if (dot == -1) {
      return false;
    }
    return _imageExtensions.contains(path.substring(dot + 1).toLowerCase());
  }

  static String fileName(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    // Bỏ tiền tố thời gian được thêm khi sao chép để tránh trùng tên.
    final separator = name.indexOf('_');
    return separator == -1 ? name : name.substring(separator + 1);
  }

  /// Cho người dùng chọn tệp và sao chép vào thư mục của ứng dụng, vì tệp
  /// do trình chọn trả về có thể là tệp tạm và bị hệ điều hành xóa.
  /// Tệp quá [maxBytes] bị bỏ ngay, vì máy chủ sẽ từ chối nó.
  static Future<PickedAttachments> pickAndStore({
    bool imagesOnly = false,
  }) async {
    final picked = await FilePicker.pickFiles(
      type: imagesOnly ? FileType.image : FileType.any,
    );
    if (picked.isEmpty) {
      return const PickedAttachments(paths: [], tooLarge: []);
    }

    final directory = await _attachmentDirectory();
    final stored = <String>[];
    final tooLarge = <String>[];
    for (final file in picked) {
      final target = File(
        '${directory.path}${Platform.pathSeparator}'
        '${newId()}_${file.name}',
      );
      final sink = target.openWrite();
      await sink.addStream(file.readAsByteStream());
      await sink.close();
      if (await target.length() > maxBytes) {
        await target.delete();
        tooLarge.add(file.name);
        continue;
      }
      stored.add(target.path);
    }
    return PickedAttachments(paths: stored, tooLarge: tooLarge);
  }

  static Future<void> deleteFiles(Iterable<String> paths) async {
    for (final path in paths) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Còn tệp trên máy chưa được tải lên.
  static bool hasPendingUpload(TaskModel task) =>
      _pendingPaths(task).any((path) => File(path).existsSync());

  static Iterable<String> _pendingPaths(TaskModel task) sync* {
    for (var index = 0; index < task.attachments.length; index++) {
      final uploaded =
          index < task.attachmentStoragePaths.length &&
          task.attachmentStoragePaths[index].isNotEmpty;
      if (!uploaded && task.attachments[index].isNotEmpty) {
        yield task.attachments[index];
      }
    }
  }

  /// Tải các tệp còn thiếu. Một tệp lỗi không chặn các tệp còn lại; trả về
  /// đường dẫn trên máy chủ theo đường dẫn trên máy, và lỗi đầu tiên gặp phải.
  static Future<({Map<String, String> uploaded, Object? error})> uploadPending(
    TaskModel task,
    String userId,
  ) async {
    final uploaded = <String, String>{};
    Object? firstError;
    for (final localPath in _pendingPaths(task).toList()) {
      final file = File(localPath);
      if (!await file.exists()) {
        continue;
      }
      if (await file.length() > maxBytes) {
        firstError ??=
            'Tệp "${fileName(localPath)}" lớn hơn 25 MB nên chỉ '
            'lưu trên máy này.';
        continue;
      }
      final name = localPath.split(RegExp(r'[\\/]')).last;
      final remotePath = 'users/$userId/tasks/${task.id}/$name';
      try {
        await FirebaseStorage.instance.ref(remotePath).putFile(file);
        uploaded[localPath] = remotePath;
      } catch (error) {
        firstError ??= error;
      }
    }
    return (uploaded: uploaded, error: firstError);
  }

  static Future<void> deleteRemoteFile(String storagePath) async {
    try {
      await FirebaseStorage.instance.ref(storagePath).delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') {
        rethrow;
      }
    }
  }

  static Future<List<String>> cacheRemoteFiles({
    required String taskId,
    required List<String> storagePaths,
    required List<String> existingPaths,
    required List<String> existingStoragePaths,
  }) async {
    final existingByStoragePath = <String, String>{};
    for (var index = 0; index < existingStoragePaths.length; index++) {
      if (existingStoragePaths[index].isNotEmpty &&
          index < existingPaths.length) {
        existingByStoragePath[existingStoragePaths[index]] =
            existingPaths[index];
      }
    }

    final directory = await _attachmentDirectory();
    final localPaths = <String>[];
    for (final storagePath in storagePaths) {
      if (storagePath.isEmpty) {
        localPaths.add('');
        continue;
      }

      final existingPath = existingByStoragePath[storagePath];
      if (existingPath != null &&
          existingPath.isNotEmpty &&
          await File(existingPath).exists()) {
        localPaths.add(existingPath);
        continue;
      }

      final fileName = Uri.decodeComponent(storagePath.split('/').last);
      final localPath =
          '${directory.path}${Platform.pathSeparator}${taskId}_$fileName';
      final file = File(localPath);
      if (!await file.exists()) {
        try {
          final bytes = await FirebaseStorage.instance
              .ref(storagePath)
              .getData(maxBytes);
          if (bytes != null) {
            await file.writeAsBytes(bytes, flush: true);
          }
        } on FirebaseException {
          // Keep the expected path so the attachment remains visible and can
          // be retried the next time its task is received from Firestore.
        }
      }
      localPaths.add(localPath);
    }
    return localPaths;
  }

  static Future<Directory> _attachmentDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(
      '${base.path}${Platform.pathSeparator}attachments',
    );
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }
}
