import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/backup_codec.dart';

void main() {
  final now = DateTime(2026, 12, 21, 9);

  TaskModel buildTask() => TaskModel(
    id: 't1',
    title: 'Nộp báo cáo',
    createdAt: DateTime(2026, 12, 1, 8),
    dueDate: DateTime(2026, 12, 21, 17, 30),
    priorityLevel: 2,
    recurrenceType: 1,
    note: 'Gửi bản PDF',
    subtasks: [SubTask(title: 'Viết phần 1', isDone: true)],
    history: [
      TaskHistoryEntry(at: DateTime(2026, 12, 2, 10), description: 'Tạo'),
    ],
    attachments: ['/data/local/file.pdf'],
    useAlarm: true,
    updatedAt: DateTime(2026, 12, 20, 12),
  );

  ExpenseModel buildExpense() => ExpenseModel(
    id: 'e1',
    amount: 50000,
    categoryId: 'food',
    date: DateTime(2026, 12, 20),
    createdAt: DateTime(2026, 12, 20, 7),
    note: 'Cơm trưa',
    updatedAt: DateTime(2026, 12, 20, 13),
  );

  test('khứ hồi giữ nguyên công việc và chi tiêu', () {
    final content = BackupCodec.encode(
      tasks: [buildTask()],
      expenses: [buildExpense()],
      now: now,
    );
    final data = BackupCodec.decode(content);

    final task = data.tasks.single;
    expect(task.id, 't1');
    expect(task.title, 'Nộp báo cáo');
    expect(task.dueDate, DateTime(2026, 12, 21, 17, 30));
    expect(task.priorityLevel, 2);
    expect(task.recurrenceType, 1);
    expect(task.note, 'Gửi bản PDF');
    expect(task.subtasks.single.title, 'Viết phần 1');
    expect(task.subtasks.single.isDone, isTrue);
    expect(task.history.single.description, 'Tạo');
    expect(task.useAlarm, isTrue);
    expect(task.updatedAt, DateTime(2026, 12, 20, 12));

    final expense = data.expenses.single;
    expect(expense.amount, 50000);
    expect(expense.categoryId, 'food');
    expect(expense.note, 'Cơm trưa');
    expect(expense.updatedAt, DateTime(2026, 12, 20, 13));
    expect(data.exportedAt, now);
  });

  test('tệp không chứa đường dẫn tệp đính kèm', () {
    final content = BackupCodec.encode(
      tasks: [buildTask()],
      expenses: const [],
      now: now,
    );
    expect(content, isNot(contains('/data/local/file.pdf')));
    final data = BackupCodec.decode(content);
    expect(data.tasks.single.attachments, isEmpty);
  });

  test('từ chối tệp không phải bản sao lưu của app', () {
    expect(
      () => BackupCodec.decode('{"hello": 1}'),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('từ chối JSON hỏng', () {
    expect(
      () => BackupCodec.decode('{không phải json'),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('từ chối phiên bản chưa hỗ trợ', () {
    final content = jsonEncode({
      'format': BackupCodec.format,
      'version': 99,
      'exportedAt': now.toUtc().toIso8601String(),
      'tasks': <Object>[],
      'expenses': <Object>[],
    });
    expect(
      () => BackupCodec.decode(content),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('không khôi phục một phần khi có mục hỏng', () {
    final content = jsonEncode({
      'format': BackupCodec.format,
      'version': BackupCodec.version,
      'exportedAt': now.toUtc().toIso8601String(),
      'tasks': [
        {'id': 'x'},
      ],
      'expenses': <Object>[],
    });
    expect(
      () => BackupCodec.decode(content),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('ngân sách, hồ sơ sức khỏe và thói quen nằm trong bản sao lưu', () {
    final content = BackupCodec.encode(
      tasks: const [],
      expenses: const [],
      monthlyBudget: 5000000,
      healthProfile: const HealthProfile(
        heightCm: 170,
        weightKg: 65,
        age: 21,
        gender: HealthGender.undisclosed,
        daysPerWeek: 4,
      ),
      habits: [
        (id: '1', name: 'Uống nước', days: {'2026-12-20', '2026-12-21'}),
      ],
      now: now,
    );
    final data = BackupCodec.decode(content);
    expect(data.monthlyBudget, 5000000);
    expect(data.healthProfile?.weightKg, 65);
    expect(data.healthProfile?.daysPerWeek, 4);
    expect(data.habits.single.name, 'Uống nước');
    expect(data.habits.single.days, hasLength(2));
  });

  test('tệp của bản app cũ chưa có phần cá nhân vẫn đọc được', () {
    final data = BackupCodec.decode(
      jsonEncode({
        'format': BackupCodec.format,
        'version': 1,
        'exportedAt': '2026-12-01T00:00:00Z',
        'tasks': <Object>[],
        'expenses': <Object>[],
      }),
    );
    expect(data.monthlyBudget, 0);
    expect(data.healthProfile, isNull);
    expect(data.habits, isEmpty);
  });
}
