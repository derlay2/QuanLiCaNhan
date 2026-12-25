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

  test('chu "ngay" trong ten viec khong tu dong thanh viec khan', () {
    // "ngày" (mỗi ngày, hằng ngày) không phải dấu hiệu khẩn; không được cộng 30 điểm.
    const plainTitles = [
      'Đọc sách mỗi ngày',
      'Tập thể dục hằng ngày',
      'Việc ngày mai',
    ];

    for (final title in plainTitles) {
      final task = TaskModel(
        id: title,
        title: title,
        createdAt: DateTime.now(),
      );

      expect(
        PriorityAlgorithm.calculatePriority(task),
        0,
        reason: 'Chữ "ngày" bị nhầm thành từ khóa khẩn trong: $title',
      );
    }
  });

  test('tu khoa co phu dinh truoc do khong lam viec thanh khan', () {
    const notUrgentTitles = [
      'Việc không gấp',
      'Chưa khẩn',
      'Không cần làm ngay',
    ];

    for (final title in notUrgentTitles) {
      final task = TaskModel(
        id: title,
        title: title,
        createdAt: DateTime.now(),
      );

      expect(
        PriorityAlgorithm.calculatePriority(task),
        0,
        reason: 'Bị coi là khẩn dù có phủ định: $title',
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
