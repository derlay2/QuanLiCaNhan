import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(String id, String title, DateTime? due, {bool done = false}) {
  return TaskModel(
    id: id,
    title: title,
    createdAt: DateTime(2026, 12, 1),
    dueDate: due,
    isCompleted: done,
  );
}

void main() {
  // Thứ Hai 21/12/2026, 09:00.
  final now = DateTime(2026, 12, 21, 9);

  final tasks = [
    _task('1', 'Nộp báo cáo', DateTime(2026, 12, 22, 17)),
    _task('2', 'Họp nhóm', DateTime(2026, 12, 23, 9, 30)),
    _task('3', 'Việc đã xong', DateTime(2026, 12, 22, 10), done: true),
    _task('4', 'Việc tuần sau', DateTime(2026, 12, 30, 8)),
    _task('5', 'Việc quá hạn', DateTime(2026, 12, 19, 8)),
  ];

  group('khoảng thời gian', () {
    test('tuần này bắt đầu từ thứ Hai và kéo dài 7 ngày', () {
      final (from, to) = ScheduleChat.weekRange(now);
      expect(from, DateTime(2026, 12, 21));
      expect(to, DateTime(2026, 12, 28));
    });

    test('tuần tới cộng thêm 7 ngày', () {
      final (from, _) = ScheduleChat.weekRange(now, weeksAhead: 1);
      expect(from, DateTime(2026, 12, 28));
    });
  });

  group('tóm tắt', () {
    test('tuần này: chỉ liệt kê việc chưa xong trong tuần', () {
      final reply = ScheduleChat.reply('tuần này có gì?', tasks, now: now);
      expect(reply.action, isNull);
      expect(reply.text, contains('2 việc'));
      expect(reply.text, contains('Nộp báo cáo'));
      expect(reply.text, contains('Họp nhóm'));
      expect(reply.text, isNot(contains('Việc đã xong')));
      expect(reply.text, isNot(contains('Việc tuần sau')));
    });

    test('3 ngày tới: nhắc việc quá hạn khi có', () {
      final reply = ScheduleChat.reply('3 ngày tới', tasks, now: now);
      expect(reply.text, contains('Nộp báo cáo'));
      expect(reply.text, contains('Còn 1 việc đã quá hạn'));
    });

    test('không có việc thì nói rõ', () {
      final reply = ScheduleChat.reply('tuần tới có gì?', const [], now: now);
      expect(reply.text, startsWith('Không có việc nào'));
    });
  });

  group('đặt lịch', () {
    test('thêm việc có thời gian tạo hành động xác nhận', () {
      final reply = ScheduleChat.reply(
        'Thêm Nộp báo cáo mai 17h',
        tasks,
        now: now,
      );
      final action = reply.action;
      expect(action, isNotNull);
      expect(action!.kind, ScheduleActionKind.add);
      expect(action.title, contains('Nộp báo cáo'));
      expect(action.dueDate, DateTime(2026, 12, 22, 17));
    });

    test('hủy việc khớp một công việc tạo hành động hủy', () {
      final reply = ScheduleChat.reply('Hủy Họp nhóm', tasks, now: now);
      expect(reply.action?.kind, ScheduleActionKind.cancel);
      expect(reply.action?.taskId, '2');
    });

    test('dời việc có thời gian mới tạo hành động dời', () {
      final reply = ScheduleChat.reply(
        'Dời Nộp báo cáo sang 24/12 10h',
        tasks,
        now: now,
      );
      expect(reply.action?.kind, ScheduleActionKind.move);
      expect(reply.action?.taskId, '1');
      expect(reply.action?.dueDate, DateTime(2026, 12, 24, 10));
    });

    test('không tìm thấy việc để hủy thì không tạo hành động', () {
      final reply = ScheduleChat.reply('Hủy Tập bơi', tasks, now: now);
      expect(reply.action, isNull);
    });

    test('thêm việc nói tự nhiên: không lấy cụm lệnh làm tên việc', () {
      final reply = ScheduleChat.reply(
        'tôi muốn thêm nộp báo cáo vào ngày 30/12',
        tasks,
        now: now,
        data: LifeData(tasks: tasks, expenses: const [], now: now),
      );
      expect(reply.action?.kind, ScheduleActionKind.add);
      expect(reply.action?.title, 'Nộp báo cáo');
      expect(reply.action?.dueDate?.day, 30);
      expect(reply.action?.dueDate?.month, 12);
    });

    test('thiếu tên việc thì hỏi lại, không tạo việc tên sai', () {
      final reply = ScheduleChat.reply(
        'tôi muốn thêm công việc vào ngày 30/12',
        tasks,
        now: now,
        data: LifeData(tasks: tasks, expenses: const [], now: now),
      );
      expect(reply.action, isNull);
      expect(reply.text, contains('việc gì'));
    });
  });
}
