import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/attachment_service.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('attachment_test');
  });
  tearDown(() => directory.delete(recursive: true));

  Future<File> file(String name, int bytes) async {
    final result = File('${directory.path}${Platform.pathSeparator}$name');
    final handle = await result.open(mode: FileMode.write);
    await handle.truncate(bytes);
    await handle.close();
    return result;
  }

  TaskModel task(List<String> paths, List<String> remote) => TaskModel(
    id: 't1',
    title: 'Nộp báo cáo',
    createdAt: DateTime(2026),
    attachments: paths,
    attachmentStoragePaths: remote,
  );

  test('nhan ra anh va ten tep goc', () {
    expect(AttachmentService.isImage('/a/b/1_anh.JPG'), isTrue);
    expect(AttachmentService.isImage('/a/b/1_bao cao.pdf'), isFalse);
    expect(AttachmentService.isImage('khong-duoi'), isFalse);
    expect(AttachmentService.fileName(r'C:\a\123_bao_cao.pdf'), 'bao_cao.pdf');
  });

  test('chi tep con tren may va chua co duong dan moi can tai len', () async {
    final local = await file('1_a.pdf', 10);
    expect(
      AttachmentService.hasPendingUpload(task([local.path], [''])),
      isTrue,
    );
    expect(
      AttachmentService.hasPendingUpload(task([local.path], ['users/x'])),
      isFalse,
    );
    expect(
      AttachmentService.hasPendingUpload(
        task(['${directory.path}/da-mat.pdf'], ['']),
      ),
      isFalse,
    );
  });

  test('tep qua 25 MB khong gui, bao ro ten tep', () async {
    final big = await file('1_phim.mp4', AttachmentService.maxBytes + 1);
    final result = await AttachmentService.uploadPending(
      task([big.path], ['']),
      'alice',
    );
    expect(result.uploaded, isEmpty);
    expect('${result.error}', contains('phim.mp4'));
  });

  test('xoa tep bo qua tep khong ton tai', () async {
    final local = await file('1_a.pdf', 10);
    await AttachmentService.deleteFiles([
      local.path,
      '${directory.path}/khong-co.pdf',
    ]);
    expect(await local.exists(), isFalse);
  });
}
