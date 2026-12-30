import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/task_search.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

import 'test_helpers.dart';

/// Thứ Tư 30/12/2026, 09:00.
final _now = DateTime(2026, 12, 30, 9);

TaskModel _task(
  String title,
  DateTime? due, {
  DateTime? end,
  List<SubTask> subtasks = const [],
  String note = '',
  bool done = false,
}) => TaskModel(
  id: title,
  title: title,
  createdAt: _now,
  dueDate: due,
  endAt: end,
  subtasks: subtasks,
  note: note,
  isCompleted: done,
);

final _tasks = [
  _task(
    'Nộp báo cáo thực tập',
    DateTime(2027, 1, 1, 21),
    subtasks: [
      SubTask(title: 'Vẽ biểu đồ', isDone: true),
      SubTask(title: 'Đọc soát chính tả'),
    ],
    note: 'Xin chữ ký giảng viên trước',
  ),
  _task('Họp nhóm', DateTime(2026, 12, 31, 9)),
  _task(
    'Gặp giảng viên',
    DateTime(2026, 12, 30, 15),
    end: DateTime(2026, 12, 30, 17),
  ),
  _task('Đóng tiền điện', DateTime(2026, 12, 30, 21)),
  _task('Dọn phòng', DateTime(2026, 12, 30, 14), done: true),
  _task('Đá bóng', DateTime(2027, 1, 2, 18, 30)),
  _task('Đọc sách', null),
];

ScheduleReply _ask(String question) =>
    ScheduleChat.reply(question, _tasks, now: _now);

/// Tên các việc được nhắc trong câu trả lời.
List<String> _listed(String text) => [
  for (final task in _tasks)
    if (RegExp(
      '^(?:- .*|")${RegExp.escape(task.title)}',
      multiLine: true,
    ).hasMatch(text))
      task.title,
];

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    useMemoryKeyStore();
    await LocalDb.init(path: Directory.systemTemp.createTempSync('tim_').path);
    await LocalDb.switchUser('tim');
    await ExpenseDb.switchUser('tim');
  });

  void expectTasks(Map<String, List<String>> cases) {
    cases.forEach((question, expected) {
      final reply = _ask(question);
      expect(
        _listed(reply.text),
        unorderedEquals(expected),
        reason: '$question => ${reply.text}',
      );
      expect(reply.action, isNull, reason: question);
    });
  }

  group('nội dung', () {
    const report = ['Nộp báo cáo thực tập'];
    test('tìm trong tên, việc con và ghi chú', () {
      expectTasks({
        'Tìm vẽ biểu đồ': report,
        'tim ve bieu do': report,
        'Tìm việc con vẽ biểu đồ': report,
        'Tìm giúp mình việc có chữ ký': report,
        'Tìm biểu đồ ở đâu?': report,
        'Việc nào có vẽ biểu đồ?': report,
        'Việc nào liên quan đến chính tả?': report,
        'Vẽ biểu đồ nằm trong việc nào?': report,
        'Tìm họp nhóm': ['Họp nhóm'],
        'Tìm "họp nhóm"': ['Họp nhóm'],
        'Tìm giảng viên': ['Nộp báo cáo thực tập', 'Gặp giảng viên'],
        'Tìm dọn phòng': ['Dọn phòng'],
        'Tìm đọc sách': ['Đọc sách'],
        'Tìm giảng viên chiều nay': ['Gặp giảng viên'],
      });
    });

    test('nói rõ khớp ở đâu và đã xong chưa', () {
      expect(
        _ask('Tìm vẽ biểu đồ').text,
        contains('Việc con: Vẽ biểu đồ (đã xong)'),
      );
      expect(_ask('Tìm chữ ký').text, contains('Ghi chú: Xin chữ ký'));
      expect(_ask('Tìm dọn phòng').text, contains('đã xong'));
    });

    test('không thấy thì nói rõ, vẫn cho thêm việc bắt đầu bằng "tìm"', () {
      final reply = _ask('Tìm phòng trọ');
      expect(reply.text, contains('không thấy việc nào có "phòng trọ"'));
      expect(reply.action?.kind, ScheduleActionKind.add);
      expect(reply.action?.title, 'Tìm phòng trọ');
      expect(_ask('Tìm phòng trọ ở đâu?').action, isNull);

      final dated = _ask('Tìm phòng trọ sáng mai 9h');
      expect(dated.action?.kind, ScheduleActionKind.add);
      expect(dated.action?.dueDate, DateTime(2026, 12, 31, 9));
      expect(dated.text, isNot(contains('không thấy')));
      expect(_ask('Tìm hiểu đề tài mai 9h').action?.title, 'Tìm hiểu đề tài');
    });

    test('gõ có dấu thì phải đúng dấu', () {
      expect(TaskSearch.answer('Tìm họp nhỏm', _tasks, now: _now), isNull);
    });
  });

  group('việc con', () {
    test('liệt kê việc con của một việc', () {
      for (final question in [
        'Báo cáo thực tập có những việc con nào?',
        'Việc con của nộp báo cáo thực tập',
        'Xem việc con báo cáo thực tập',
        'bao cao thuc tap co nhung viec con nao',
        'Nộp báo cáo thực tập gồm các bước nào?',
      ]) {
        final text = _ask(question).text;
        expect(text, contains('có 2 việc con, đã xong 1'), reason: question);
        expect(text, contains('✓ Vẽ biểu đồ'), reason: question);
        expect(text, contains('○ Đọc soát chính tả'), reason: question);
      }
    });

    test('chỉ phần chưa xong, không có việc con', () {
      final open = _ask('Việc con nào chưa xong?').text;
      expect(open, contains('Đọc soát chính tả'));
      expect(open, isNot(contains('Vẽ biểu đồ')));
      expect(
        _ask('Họp nhóm có việc con nào?').text,
        '"Họp nhóm" chưa có việc con nào.',
      );
    });

    test('"việc còn lại" không phải việc con', () {
      expect(TaskSearch.answer('Hôm nay việc còn lại là gì?', _tasks), isNull);
      expect(TaskSearch.answer('Việc nào chưa xong?', _tasks), isNull);
    });
  });

  group('buổi và giờ', () {
    const meet = ['Gặp giảng viên'];
    const bill = ['Đóng tiền điện'];
    const team = ['Họp nhóm'];
    test('theo buổi', () {
      expectTasks({
        'Chiều nay có gì?': meet,
        'chieu nay co gi': meet,
        'Chiều nay rảnh không?': meet,
        'Lịch chiều nay': meet,
        'Tối nay làm gì?': bill,
        'toi nay co viec gi': bill,
        'Tối nay tôi có việc gì?': bill,
        'Buổi tối hôm nay có gì?': bill,
        'Sáng mai có việc gì?': team,
        'Sáng thứ 5 có gì?': team,
        'Tối 1/1 có gì?': ['Nộp báo cáo thực tập'],
        'Tối thứ bảy có gì?': ['Đá bóng'],
        'Tối mai có gì?': [],
        'Các buổi tối tuần này có gì?': [
          'Đóng tiền điện',
          'Nộp báo cáo thực tập',
          'Đá bóng',
        ],
        'Tối cuối tuần này có gì?': ['Đá bóng'],
        'Tìm việc chiều nay': meet,
        'Tìm việc ngày mai': team,
      });
    });

    test('theo giờ', () {
      expectTasks({
        '15h hôm nay có gì?': meet,
        '3h chiều nay có gì?': meet,
        '3 giờ có việc gì?': meet,
        'Chiều nay lúc 3h có gì?': meet,
        'ba giờ chiều nay có gì?': meet,
        '16h hôm nay có bận không?': meet,
        '17h hôm nay có gì?': [],
        'Lúc 9 giờ sáng mai có gì không?': team,
        '9h mai có rảnh không?': team,
        'Từ 14h đến 18h hôm nay có việc gì?': meet,
        'Từ 2h đến 6h chiều nay có gì?': meet,
        '14h-22h hôm nay có gì?': [...meet, ...bill],
        'Sau 18h hôm nay có gì?': bill,
        'Trước 12h trưa mai có gì?': team,
        '18h30 thứ 7 có gì?': ['Đá bóng'],
      });
    });

    test('câu trả lời kèm buổi, giờ và số việc đã xong', () {
      expect(
        _ask('Chiều nay có gì?').text,
        'Buổi chiều hôm nay có 1 việc:\n- 15:00 Gặp giảng viên',
      );
      expect(
        _ask('14h hôm nay có gì?').text,
        'Lúc 14:00 hôm nay không còn việc nào, đã xong 1 việc.',
      );
      expect(
        _ask('Tối mai có gì?').text,
        'Buổi tối ngày mai không có việc nào.',
      );
      expect(
        _ask('Các buổi tối tuần này có gì?').text,
        contains('- Thứ Tư 30/12 21:00: Đóng tiền điện'),
      );
    });

    test('câu không hỏi lịch thì để phần khác trả lời', () {
      for (final question in [
        'Chiều nay ăn gì?',
        'Tối nay thời tiết thế nào?',
        'Hôm nay có việc gì?',
        'Tuần này có gì?',
        'Tối nay chi bao nhiêu?',
        'Họp nhóm lúc mấy giờ?',
        'Tối nay họp lớp',
        'Làm việc sáng mai 8h',
        'Sáng nay cà phê 35k',
      ]) {
        expect(
          TaskSearch.answer(question, _tasks, now: _now),
          isNull,
          reason: question,
        );
      }
    });
  });

  test('màn hình hỏi đáp dùng chung cách tìm', () {
    String? ask(String question) => LifeAssistant.answerDirectly(
      question,
      LifeData(
        tasks: _tasks,
        expenses: const [],
        profile: null,
        monthlyBudget: 0,
        now: _now,
      ),
    );
    expect(ask('Chiều nay có gì?'), contains('15:00 Gặp giảng viên'));
    expect(ask('Tìm vẽ biểu đồ'), contains('Nộp báo cáo thực tập'));
  });

  test('lệnh cũ giữ nguyên', () {
    expect(_ask('Hủy họp nhóm').action?.kind, ScheduleActionKind.cancel);
    expect(
      _ask('Dời họp nhóm sang 15h chiều mai').action?.kind,
      ScheduleActionKind.move,
    );
    expect(
      _ask('Thêm tìm nhà trọ mai 9h').action?.kind,
      ScheduleActionKind.add,
    );
    expect(_ask('Tối nay cà phê 35k').action?.kind, ScheduleActionKind.money);
  });

  test('ô "Tìm việc" tìm cả việc con và ghi chú', () {
    expect(TaskSearch.matches(_tasks.first, 'bieu do'), isTrue);
    expect(TaskSearch.matches(_tasks.first, 'chữ ký'), isTrue);
    expect(TaskSearch.matches(_tasks.first, 'báo cáo'), isTrue);
    expect(TaskSearch.matches(_tasks.first, 'họp'), isFalse);
    expect(TaskSearch.matches(_tasks.first, ''), isTrue);
  });
}
