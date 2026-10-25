import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../models/task_model.dart';

class AttachmentService {
  AttachmentService._();

  static const _maxDownloadBytes = 25 * 1024 * 1024;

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
  static Future<List<String>> pickAndStore({bool imagesOnly = false}) async {
    final picked = await FilePicker.pickFiles(
      type: imagesOnly ? FileType.image : FileType.any,
    );
    if (picked.isEmpty) {
      return const [];
    }

    final directory = await _attachmentDirectory();
    final stored = <String>[];
    for (final file in picked) {
      final target = File(
        '${directory.path}${Platform.pathSeparator}'
        '${DateTime.now().microsecondsSinceEpoch}_${file.name}',
      );
      final sink = target.openWrite();
      await sink.addStream(file.readAsByteStream());
      await sink.close();
      stored.add(target.path);
    }
    return stored;
  }

  static Future<void> deleteFiles(Iterable<String> paths) async {
    for (final path in paths) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  static Future<void> uploadPending(TaskModel task, String userId) async {
    final storagePaths = List<String>.generate(
      task.attachments.length,
      (index) => index < task.attachmentStoragePaths.length
          ? task.attachmentStoragePaths[index]
          : '',
    );

    for (var index = 0; index < task.attachments.length; index++) {
      if (storagePaths[index].isNotEmpty) {
        continue;
      }

      final localPath = task.attachments[index];
      final file = File(localPath);
      if (localPath.isEmpty || !await file.exists()) {
        continue;
      }

      final name = localPath.split(RegExp(r'[\\/]')).last;
      final remotePath = 'users/$userId/tasks/${task.id}/$name';
      await FirebaseStorage.instance.ref(remotePath).putFile(file);
      storagePaths[index] = remotePath;
    }

    task.attachmentStoragePaths = storagePaths;
    if (task.isInBox) {
      await task.save();
    }
  }

  static Future<void> deleteRemoteFiles(Iterable<String> storagePaths) async {
    for (final storagePath in storagePaths) {
      if (storagePath.isEmpty) {
        continue;
      }
      try {
        await FirebaseStorage.instance.ref(storagePath).delete();
      } on FirebaseException catch (error) {
        if (error.code != 'object-not-found') {
          rethrow;
        }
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
              .getData(_maxDownloadBytes);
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
