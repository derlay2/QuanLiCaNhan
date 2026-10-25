import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/priority_algorithm.dart';

void main() {
  TaskModel taskWithDeadline(DateTime dueDate) => TaskModel(
    id: 'test',
    title: 'Cong viec',
    createdAt: DateTime.now(),
    dueDate: dueDate,
  );

  test('phan biet cong viec qua han', () {
    final now = DateTime.now();
    final task = taskWithDeadline(now.subtract(const Duration(minutes: 1)));

    expect(PriorityAlgorithm.statusFor(task, now: now), PriorityStatus.overdue);
    expect(
      PriorityAlgorithm.calculatePriority(task),
      greaterThanOrEqualTo(100),
    );
  });

  test('phan biet cong viec sap den han', () {
    final now = DateTime.now();
    final task = taskWithDeadline(now.add(const Duration(hours: 12)));

    expect(PriorityAlgorithm.statusFor(task, now: now), PriorityStatus.dueSoon);
  });

  test('phan biet cong viec binh thuong', () {
    final now = DateTime.now();
    final task = taskWithDeadline(now.add(const Duration(days: 5)));

    expect(PriorityAlgorithm.statusFor(task, now: now), PriorityStatus.normal);
  });

  test('nhan dien tu khoa uu tien tieng Viet co dau va khong dau', () {
    const urgentTitles = [
      'Viec gap can xu ly',
      'Cong viec QUAN TRONG',
      'Lam ngay hom nay',
      'Xu ly khan cap',
      'Can lam ngay',
      'Uu tien cao cho bao cao',
      'Việc gấp cần xử lý',
      'Công việc khẩn cấp',
    ];

    for (final title in urgentTitles) {
      final task = TaskModel(
        id: title,
        title: title,
        createdAt: DateTime.now(),
      );

      expect(
        PriorityAlgorithm.calculatePriority(task),
        30,
        reason: 'Khong nhan dien tu khoa uu tien trong: $title',
      );
    }
  });

  test('khong cong diem cho tu khoa ngoai tieng Viet', () {
    final task = TaskModel(
      id: 'english-title',
      title: 'URGENT TASK',
      createdAt: DateTime.now(),
    );

    expect(PriorityAlgorithm.calculatePriority(task), 0);
  });
}
