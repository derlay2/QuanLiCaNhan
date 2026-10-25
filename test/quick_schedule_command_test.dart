import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/quick_schedule_command.dart';

void main() {
  final now = DateTime(2026, 9, 6, 10);
  final task = TaskModel(
    id: 'task-1',
    title: 'Họp nhóm',
    createdAt: now,
    dueDate: DateTime(2026, 9, 8, 9),
  );

  test('phan tich lenh them cong viec va han chot', () {
    final command = QuickScheduleCommandParser.parse(
      'Thêm nộp báo cáo thứ 3 lúc 10 giờ',
      [task],
      now: now,
    );

    expect(command.action, QuickScheduleAction.add);
    expect(command.title, 'Nộp báo cáo');
    expect(command.dueDate, DateTime(2026, 9, 8, 10));
  });

  test('phan tich lenh doi ngay va tim dung task', () {
    final command = QuickScheduleCommandParser.parse(
      'Dời họp nhóm từ thứ ba sang thứ năm lúc 9 giờ',
      [task],
      now: now,
    );

    expect(command.action, QuickScheduleAction.move);
    expect(command.candidates.single.id, task.id);
    expect(command.dueDate, DateTime(2026, 9, 10, 9));
  });

  test('phan tich lenh huy va tim task khong phan biet dau', () {
    final command = QuickScheduleCommandParser.parse('Hủy họp nhom', [
      task,
    ], now: now);

    expect(command.action, QuickScheduleAction.cancel);
    expect(command.candidates.single.id, task.id);
  });

  test('tu choi lenh doi khong co ngay dich', () {
    final command = QuickScheduleCommandParser.parse(
      'Dời họp nhóm sang hôm nào đó',
      [task],
      now: now,
    );

    expect(command.action, QuickScheduleAction.invalid);
    expect(command.error, contains('ngày/giờ mới'));
  });
}
