import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/sync_service.dart';

void main() {
  test('chuyen cong viec sang Firestore va doc lai khong mat du lieu', () {
    final task = TaskModel(
      id: '123',
      title: 'Báo cáo',
      createdAt: DateTime(2026, 9, 1, 8),
      dueDate: DateTime(2026, 9, 2, 17, 30),
      isCompleted: true,
      categoryId: 'study',
      priorityLevel: 2,
      recurrenceType: 1,
      nextTaskId: '456',
      completedAt: DateTime(2026, 9, 2, 16),
      note: 'Gửi cho thầy',
      subtasks: [
        SubTask(title: 'Viết', isDone: true),
        SubTask(title: 'Soát lỗi'),
      ],
      attachments: ['/local/only.png'],
      attachmentStoragePaths: ['users/u1/tasks/123/photo.png'],
      history: [
        TaskHistoryEntry(at: DateTime(2026, 9, 1, 8), description: 'Tạo'),
      ],
      useAlarm: true,
      updatedAt: DateTime(2026, 9, 2, 16),
    );

    final map = SyncService.taskToMap(task);
    expect(map['deleted'], isFalse);
    expect(map.containsKey('attachments'), isFalse);
    expect(map['attachmentMetadataVersion'], 1);
    expect(map['attachmentStoragePaths'], ['users/u1/tasks/123/photo.png']);

    final restored = SyncService.taskFromMap('123', map);
    expect(restored.title, task.title);
    expect(restored.createdAt, task.createdAt);
    expect(restored.dueDate, task.dueDate);
    expect(restored.isCompleted, isTrue);
    expect(restored.categoryId, 'study');
    expect(restored.priorityLevel, 2);
    expect(restored.recurrenceType, 1);
    expect(restored.nextTaskId, '456');
    expect(restored.completedAt, task.completedAt);
    expect(restored.note, task.note);
    expect(restored.subtasks.map((s) => (s.title, s.isDone)), [
      ('Viết', true),
      ('Soát lỗi', false),
    ]);
    expect(restored.history.single.description, 'Tạo');
    expect(restored.useAlarm, isTrue);
    expect(restored.updatedAt, task.updatedAt);
    expect(restored.attachmentStoragePaths, task.attachmentStoragePaths);
    expect(restored.attachmentMetadataAvailable, isTrue);
    // Đường dẫn file local không được gửi lên Firestore.
    expect(restored.attachments, isEmpty);
  });

  test('nhan dien task cu chua co metadata tep dinh kem', () {
    final restored = SyncService.taskFromMap('old', {
      'title': 'Task cũ',
      'createdAt': DateTime(2026, 1, 1).millisecondsSinceEpoch,
      'updatedAt': DateTime(2026, 1, 1).millisecondsSinceEpoch,
    });

    expect(restored.attachmentMetadataAvailable, isFalse);
    expect(restored.attachmentStoragePaths, isEmpty);
  });

  test('cong viec cu chua co updatedAt dung thoi diem tao', () {
    final task = TaskModel(
      id: '1',
      title: 'Cũ',
      createdAt: DateTime(2026, 1, 1),
    );

    expect(
      SyncService.taskToMap(task)['updatedAt'],
      DateTime(2026, 1, 1).millisecondsSinceEpoch,
    );
  });
}
