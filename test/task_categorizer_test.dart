import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/task_categorizer.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';

void main() {
  group('TaskCategorizer', () {
    test('đoán đúng danh mục từ nội dung', () {
      expect(TaskCategorizer.suggest('Nộp báo cáo'), 'work');
      expect(TaskCategorizer.suggest('Họp nhóm 9h'), 'work');
      expect(TaskCategorizer.suggest('Khám răng'), 'health');
      expect(TaskCategorizer.suggest('Tập thể dục buổi sáng'), 'health');
      expect(TaskCategorizer.suggest('Ôn thi toán'), 'study');
      expect(TaskCategorizer.suggest('Mua quà sinh nhật mẹ'), 'personal');
    });

    test('không khớp từ nằm trong từ khác', () {
      // "tập trung" không phải việc tập thể dục; "quá hạn" không phải quà.
      expect(
        TaskCategorizer.suggest('Tập trung đọc tài liệu'),
        isNot('health'),
      );
      expect(TaskCategorizer.suggest('Việc quá hạn'), isNot('personal'));
    });

    test('từ khóa không có thì mạng nơ-ron đoán', () {
      expect(TaskCategorizer.suggest('Đọc sách'), 'study');
    });

    test('không đoán được thì trả về null', () {
      expect(TaskCategorizer.suggest(''), isNull);
    });
  });

  group('Phân loại câu thêm lịch nhắc', () {
    final now = DateTime(2026, 12, 21, 9);
    final tasks = <TaskModel>[];
    final data = LifeData(tasks: tasks, expenses: const [], now: now);

    test('thêm lịch nhắc không có nội dung thì hỏi lại, không tạo việc', () {
      final reply = ScheduleChat.reply(
        'thêm lịch nhắc',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.action, isNull);
      expect(reply.text, contains('Bạn muốn nhắc việc gì'));
    });

    test('có giờ nhưng không có nội dung vẫn hỏi lại', () {
      final reply = ScheduleChat.reply(
        'thêm lịch nhắc mai 17h',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.action, isNull);
      expect(reply.text, contains('Bạn muốn nhắc việc gì'));
    });

    test('có nội dung thì đề xuất thêm kèm danh mục tự đoán', () {
      final reply = ScheduleChat.reply(
        'thêm lịch nhắc nộp báo cáo mai 17h',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.action, isNotNull);
      expect(reply.action!.title, 'Nộp báo cáo');
      expect(reply.action!.categoryId, 'work');
    });

    test('nội dung khám bệnh được xếp vào sức khỏe', () {
      final reply = ScheduleChat.reply(
        'thêm khám răng ngày 30/12',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.action?.categoryId, 'health');
    });
  });
}
