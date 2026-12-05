import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'test_helpers.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';

void main() {
  setUpAll(() async {
    useMemoryKeyStore();
    final dir = Directory.systemTemp.createTempSync('local_db_test_');
    await LocalDb.init(path: dir.path);
  });

  setUp(() async {
    await LocalDb.clearTasks();
  });

  test(
    'tao cong viec voi tieu de da cat khoang trang va chua duoc hoan thanh',
    () async {
      final task = await LocalDb.createTask(
        title: '  Nop bao cao  ',
        dueDate: DateTime(2026, 12, 10, 9),
      );

      expect(task.title, 'Nop bao cao');
      expect(task.isCompleted, isFalse);
      expect(LocalDb.getTask(task.id), isNotNull);
      expect(LocalDb.getAllTasks().map((t) => t.id), contains(task.id));
    },
  );

  test('danh dau hoan thanh roi bo danh dau', () async {
    final task = await LocalDb.createTask(title: 'Viec A');

    await LocalDb.toggleCompleted(task.id);
    expect(LocalDb.getTask(task.id)!.isCompleted, isTrue);

    await LocalDb.toggleCompleted(task.id);
    expect(LocalDb.getTask(task.id)!.isCompleted, isFalse);
  });

  test('xoa cong viec roi khoi phuc lai duoc', () async {
    final task = await LocalDb.createTask(title: 'Viec can khoi phuc');

    await LocalDb.deleteTask(task.id);
    expect(LocalDb.getTask(task.id), isNull);

    await LocalDb.restoreTask(task);
    expect(LocalDb.getTask(task.id)?.title, 'Viec can khoi phuc');
  });

  test('xoa cong viec dong bo tu xa khoi may', () async {
    final task = await LocalDb.createTask(title: 'Tu may khac');
    final remote = task;
    await LocalDb.deleteFromRemote(remote.id);
    expect(LocalDb.getTask(remote.id), isNull);
  });
}
