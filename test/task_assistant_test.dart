import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/task_assistant.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(String title, {DateTime? due, bool done = false}) => TaskModel(
  id: title,
  title: title,
  createdAt: DateTime(2026, 9, 1),
  dueDate: due,
  isCompleted: done,
);

void main() {
  // Chu nhat 06/09/2026, 10:00.
  final now = DateTime(2026, 9, 6, 10, 0);
  final tasks = [
    _task('Nop bao cao', due: DateTime(2026, 9, 4, 17)), // qua han
    _task('Hop nhom', due: DateTime(2026, 9, 6, 15)), // hom nay
    _task('Mua sua', due: DateTime(2026, 9, 7, 8, 30)), // ngay mai
    _task('Viec da xong', due: DateTime(2026, 9, 5), done: true),
  ];

  test('tra loi cau hoi qua han', () {
    final answer = TaskAssistant.answerDirectly(
      'Việc nào quá hạn?',
      tasks,
      now: now,
    );
    expect(answer, contains('Nop bao cao'));
    expect(answer, isNot(contains('Hop nhom')));
  });

  test('tra loi cong viec hom nay va ngay mai', () {
    expect(
      TaskAssistant.answerDirectly('hôm nay có việc gì', tasks, now: now),
      contains('Hop nhom'),
    );
    expect(
      TaskAssistant.answerDirectly('Ngày mai có việc gì?', tasks, now: now),
      contains('Mua sua'),
    );
  });

  test('viec da hoan thanh khong duoc tinh', () {
    final answer = TaskAssistant.answerDirectly(
      'Bao nhiêu việc?',
      tasks,
      now: now,
    );
    expect(answer, 'Bạn còn 3 công việc chưa xong.');
  });

  test('ngay hom nay khong co viec thi noi ro', () {
    final answer = TaskAssistant.answerDirectly('hôm nay có gì', [
      _task('Mua sua', due: DateTime(2026, 9, 7)),
    ], now: now);
    expect(answer, 'Hôm nay không có công việc nào đến hạn.');
  });

  test('cau hoi khac tra ve null de chuyen cho model', () {
    expect(
      TaskAssistant.answerDirectly(
        'Kế hoạch tuần này thế nào?',
        tasks,
        now: now,
      ),
      isNull,
    );
  });

  test('prompt cho model co ngu canh cong viec va cau hoi', () {
    final prompt = TaskAssistant.promptFor('Có gì gấp không?', tasks);
    expect(prompt, contains('Nop bao cao'));
    expect(prompt, contains('Có gì gấp không?'));
    expect(prompt, isNot(contains('Viec da xong')));
  });
}
