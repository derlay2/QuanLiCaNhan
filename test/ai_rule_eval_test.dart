// Bộ đánh giá 49 ca cho phần AI chạy bằng luật trên máy (không gọi mô hình).
// Mốc thời gian: thứ Hai 21/12/2026, 09:00.
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/utils/voice_task_parser.dart';

final _now = DateTime(2026, 12, 21, 9);

TaskModel _task(
  String id,
  String title,
  DateTime? due, {
  bool done = false,
  int priority = 1,
}) => TaskModel(
  id: id,
  title: title,
  createdAt: DateTime(2026, 12, 1),
  dueDate: due,
  isCompleted: done,
  priorityLevel: priority,
);

final _tasks = [
  _task('1', 'Nộp báo cáo', DateTime(2026, 12, 21, 17), priority: 2),
  _task('2', 'Họp nhóm', DateTime(2026, 12, 22, 9, 30)),
  _task('3', 'Mua quà', DateTime(2026, 12, 19, 8)),
  _task('4', 'Việc đã xong', DateTime(2026, 12, 21, 10), done: true),
  _task('5', 'Đi khám', DateTime(2026, 12, 25, 14), priority: 0),
  _task('6', 'Đọc sách', null),
];

ExpenseModel _expense(String id, int amount, DateTime date) => ExpenseModel(
  id: id,
  amount: amount,
  categoryId: 'food',
  date: date,
  createdAt: date,
);

LifeData _data({
  List<TaskModel>? tasks,
  List<ExpenseModel> expenses = const [],
  HealthProfile? profile,
  int budget = 0,
}) => LifeData(
  tasks: tasks ?? _tasks,
  expenses: expenses,
  profile: profile,
  monthlyBudget: budget,
  now: _now,
);

void main() {
  group('A. Hỏi đáp công việc (luật)', () {
    test('A01 việc quá hạn liệt kê đúng việc trễ hạn', () {
      final answer = LifeAssistant.answerDirectly('Việc nào quá hạn?', _data());
      expect(answer, contains('Mua quà'));
      expect(answer, isNot(contains('Họp nhóm')));
    });

    test(
      'A02 hôm nay có việc gì: có việc hôm nay, không có việc ngày khác',
      () {
        final answer = LifeAssistant.answerDirectly(
          'Hôm nay có việc gì?',
          _data(),
        );
        expect(answer, contains('Nộp báo cáo'));
        expect(answer, isNot(contains('Họp nhóm')));
      },
    );

    test('A03 ngày mai có việc gì: trả về việc ngày 22/12', () {
      final answer = LifeAssistant.answerDirectly(
        'Ngày mai có việc gì?',
        _data(),
      );
      expect(answer, contains('Họp nhóm'));
    });

    test('A04 việc đã hoàn thành không được tính vào hôm nay', () {
      final answer = LifeAssistant.answerDirectly(
        'Hôm nay có việc gì?',
        _data(),
      );
      expect(answer, isNot(contains('Việc đã xong')));
    });

    test('A05 nên làm gì trước: trả lời khác rỗng', () {
      final answer = LifeAssistant.answerDirectly('Nên làm gì trước?', _data());
      expect(answer, isNotNull);
      expect(answer, isNotEmpty);
    });

    test('A06 không có việc quá hạn thì nói rõ', () {
      final answer = LifeAssistant.answerDirectly(
        'Việc nào quá hạn?',
        _data(tasks: [_tasks[0], _tasks[1]]),
      );
      expect(answer, contains('Không có'));
    });
  });

  group('B. Chi tiêu và ngân sách (luật)', () {
    final expenses = [
      _expense('e1', 50000, DateTime(2026, 12, 21)),
      _expense('e2', 30000, DateTime(2026, 12, 5)),
      _expense('e3', 40000, DateTime(2026, 11, 20)), // tháng trước
    ];

    test('B01 tháng này đã chi: cộng đúng khoản trong tháng', () {
      final answer = LifeAssistant.answerDirectly(
        'Tháng này tôi đã chi bao nhiêu?',
        _data(expenses: expenses),
      );
      expect(answer, contains('80'));
      expect(answer, isNot(contains('120')));
    });

    test('B02 ngân sách còn lại = ngân sách trừ đã chi', () {
      final answer = LifeAssistant.answerDirectly(
        'Ngân sách còn lại bao nhiêu?',
        _data(expenses: expenses, budget: 1000000),
      );
      expect(answer, contains('920'));
    });

    test('B03 chưa đặt ngân sách thì hướng dẫn đặt', () {
      final answer = LifeAssistant.answerDirectly(
        'Ngân sách còn lại bao nhiêu?',
        _data(expenses: expenses),
      );
      expect(answer, contains('chưa đặt ngân sách'));
    });

    test('B04 vượt ngân sách thì báo vượt', () {
      final answer = LifeAssistant.answerDirectly(
        'Ngân sách còn lại bao nhiêu?',
        _data(expenses: expenses, budget: 50000),
      );
      expect(answer, contains('vượt'));
    });

    test('B05 chi tiêu không có khoản nào vẫn trả lời được', () {
      final answer = LifeAssistant.answerDirectly(
        'Tháng này tôi đã chi bao nhiêu?',
        _data(),
      );
      expect(answer, isNotNull);
    });
  });

  group('C. Sức khỏe (luật)', () {
    const profile = HealthProfile(
      heightCm: 170,
      weightKg: 65,
      age: 25,
      gender: HealthGender.man,
    );

    test('C01 BMI tính đúng: 65 kg, 170 cm khoảng 22.5', () {
      final answer = LifeAssistant.answerDirectly(
        'BMI của tôi là bao nhiêu?',
        _data(profile: profile),
      );
      expect(answer, contains('22'));
    });

    test('C02 chưa có hồ sơ thì vẫn trả lời (không bịa số)', () {
      final answer = LifeAssistant.answerDirectly(
        'BMI của tôi là bao nhiêu?',
        _data(),
      );
      expect(answer, isNotNull);
      expect(answer, isNot(contains('22.')));
    });

    test('C03 hôm nay tôi tập gì: có kế hoạch khi có hồ sơ', () {
      final answer = LifeAssistant.answerDirectly(
        'Hôm nay tôi tập gì?',
        _data(profile: profile),
      );
      expect(answer, isNotNull);
    });
  });

  group('D. Đặt lịch qua chat', () {
    test('D01 thêm việc có giờ tạo hành động thêm đúng ngày giờ', () {
      final reply = ScheduleChat.reply(
        'Thêm Nộp báo cáo mai 17h',
        _tasks,
        now: _now,
      );
      expect(reply.action?.kind, ScheduleActionKind.add);
      expect(reply.action?.title, contains('Nộp báo cáo'));
      expect(reply.action?.dueDate, DateTime(2026, 12, 22, 17));
    });

    test('D02 thêm việc không giờ vẫn tạo hành động, không có hạn', () {
      final reply = ScheduleChat.reply('Thêm Gọi mẹ', _tasks, now: _now);
      expect(reply.action?.kind, ScheduleActionKind.add);
      expect(reply.action?.dueDate, isNull);
    });

    test('D03 chỉ gõ "Thêm" không tạo hành động', () {
      final reply = ScheduleChat.reply('Thêm', _tasks, now: _now);
      expect(reply.action, isNull);
    });

    test('D04 dời việc sang thứ sáu 10h', () {
      final reply = ScheduleChat.reply(
        'Dời Họp nhóm sang thứ sáu 10h',
        _tasks,
        now: _now,
      );
      expect(reply.action?.kind, ScheduleActionKind.move);
      expect(reply.action?.taskId, '2');
      expect(reply.action?.dueDate, DateTime(2026, 12, 25, 10));
    });

    test('D05 dời việc nhưng thiếu giờ thì không tạo hành động', () {
      final reply = ScheduleChat.reply('Dời Họp nhóm', _tasks, now: _now);
      expect(reply.action, isNull);
    });

    test('D06 hủy việc có thật tạo hành động hủy đúng id', () {
      final reply = ScheduleChat.reply('Hủy Đi khám', _tasks, now: _now);
      expect(reply.action?.kind, ScheduleActionKind.cancel);
      expect(reply.action?.taskId, '5');
    });

    test('D07 hủy việc không tồn tại báo không tìm thấy', () {
      final reply = ScheduleChat.reply('Hủy Tập bơi', _tasks, now: _now);
      expect(reply.action, isNull);
      expect(reply.text, contains('Không tìm thấy'));
    });

    test('D08 câu không lệnh có giờ được đề nghị thêm việc', () {
      final reply = ScheduleChat.reply(
        'Nộp báo cáo mai 17h',
        _tasks,
        now: _now,
        data: _data(),
      );
      expect(reply.action?.kind, ScheduleActionKind.add);
    });

    test('D09 câu hỏi không bị coi là lệnh thêm', () {
      final reply = ScheduleChat.reply(
        'Việc nào quá hạn?',
        _tasks,
        now: _now,
        data: _data(),
      );
      expect(reply.action, isNull);
    });

    test('D10 chuỗi rỗng hiện hướng dẫn', () {
      final reply = ScheduleChat.reply('   ', _tasks, now: _now);
      expect(reply.text, contains('Mình có thể giúp'));
      expect(reply.action, isNull);
    });
  });

  group('E. Tóm tắt theo tuần và số ngày', () {
    test('E01 tuần này liệt kê việc chưa xong trong tuần', () {
      final reply = ScheduleChat.reply('Tuần này có gì?', _tasks, now: _now);
      expect(reply.text, contains('Nộp báo cáo'));
      expect(reply.text, contains('Họp nhóm'));
      expect(reply.text, contains('Đi khám'));
    });

    test('E02 tuần này không liệt kê việc đã xong', () {
      final reply = ScheduleChat.reply('Tuần này có gì?', _tasks, now: _now);
      expect(reply.text, isNot(contains('Việc đã xong')));
    });

    test('E03 tuần tới không có việc thì nói rõ', () {
      final reply = ScheduleChat.reply('Tuần tới có gì?', _tasks, now: _now);
      expect(reply.text, startsWith('Không có việc nào'));
    });

    test('E04 3 ngày tới không gồm việc ngoài khoảng', () {
      final reply = ScheduleChat.reply('3 ngày tới', _tasks, now: _now);
      expect(reply.text, contains('Họp nhóm'));
      expect(reply.text, isNot(contains('Đi khám')));
    });

    test('E05 mấy ngày tới mặc định 3 ngày', () {
      final reply = ScheduleChat.reply(
        'Mấy ngày tới có gì?',
        _tasks,
        now: _now,
      );
      expect(reply.text, contains('Nộp báo cáo'));
    });

    test('E06 có việc quá hạn thì tóm tắt nhắc số lượng', () {
      final reply = ScheduleChat.reply('3 ngày tới', _tasks, now: _now);
      expect(reply.text, contains('quá hạn'));
    });

    test('E07 tóm tắt tuần có nhãn ngày đúng thứ', () {
      final reply = ScheduleChat.reply('Tuần này có gì?', _tasks, now: _now);
      expect(reply.text, contains('Thứ Hai 21/12'));
      expect(reply.text, contains('Thứ Ba 22/12'));
    });

    test('E08 tuần không có việc: khoảng ngày ghi đúng', () {
      final text = ScheduleChat.rangeSummary(
        const [],
        DateTime(2026, 12, 21),
        DateTime(2026, 12, 28),
        now: _now,
      );
      expect(text, 'Không có việc nào từ 21/12 đến 27/12.');
    });

    test('E09 việc không có hạn không xuất hiện trong tóm tắt', () {
      final text = ScheduleChat.rangeSummary(
        _tasks,
        DateTime(2026, 12, 21),
        DateTime(2026, 12, 28),
        now: _now,
      );
      expect(text, isNot(contains('Đọc sách')));
    });

    test('E10 tuần bắt đầu từ thứ Hai, ngày Chủ nhật cho ra thứ Hai trước', () {
      final (from, to) = ScheduleChat.weekRange(DateTime(2026, 12, 27, 12));
      expect(from, DateTime(2026, 12, 21));
      expect(to, DateTime(2026, 12, 28));
    });
  });

  group('F. Bộ phân tích giọng nói và văn bản tự do', () {
    test('F01 tách tên việc và giờ "mai 17h"', () {
      final parsed = VoiceTaskParser.parse('Nộp báo cáo mai 17h', now: _now);
      expect(parsed.title, 'Nộp báo cáo');
      expect(parsed.dueDate, DateTime(2026, 12, 22, 17));
    });

    test('F02 "3 tiếng nữa" tính từ thời điểm hiện tại', () {
      final parsed = VoiceTaskParser.parse('Đi khám 3 tiếng nữa', now: _now);
      expect(parsed.dueDate, _now.add(const Duration(hours: 3)));
    });

    test('F03 "chiều nay 15h30" cho đúng giờ', () {
      final parsed = VoiceTaskParser.parse(
        'Gọi cho mẹ chiều nay 15h30',
        now: _now,
      );
      expect(parsed.dueDate, DateTime(2026, 12, 21, 15, 30));
    });

    test('F04 ngày cụ thể "25/12 10h"', () {
      final parsed = VoiceTaskParser.parse('Gặp khách 25/12 10h', now: _now);
      expect(parsed.dueDate, DateTime(2026, 12, 25, 10));
    });

    test('F05 việc không có thời gian giữ nguyên tiêu đề', () {
      final parsed = VoiceTaskParser.parse('Mua sữa', now: _now);
      expect(parsed.dueDate, isNull);
      expect(parsed.title, 'Mua sữa');
    });

    test('F06 "hàng tuần 8h" nhận lặp lại theo tuần', () {
      final parsed = VoiceTaskParser.parse('Họp hàng tuần 8h', now: _now);
      expect(parsed.recurrence, TaskRecurrence.weekly);
    });

    test('F07 có chữ "báo thức" thì đề nghị đổ chuông', () {
      final parsed = VoiceTaskParser.parse(
        'Báo thức dậy sớm mai 6h',
        now: _now,
      );
      expect(parsed.useAlarm, isTrue);
    });

    test('F08 "ưu tiên cao" nhận mức ưu tiên cao', () {
      final parsed = VoiceTaskParser.parse(
        'Nộp đơn ưu tiên cao mai 9h',
        now: _now,
      );
      expect(parsed.priority, TaskPriority.high);
    });

    test('F09 giờ đã qua trong ngày được chuyển sang ngày mai', () {
      final parsed = VoiceTaskParser.parse('Uống thuốc 7h', now: _now);
      expect(parsed.dueDate, DateTime(2026, 12, 22, 7));
    });

    test('F10 câu chỉ có giờ không gây lỗi và giữ tiêu đề', () {
      final parsed = VoiceTaskParser.parse('7h', now: _now);
      expect(parsed.title.isNotEmpty || parsed.dueDate != null, isTrue);
    });
  });

  group('G. Câu ngoài phạm vi luật (phải chuyển sang mô hình)', () {
    test('G01 kể chuyện cười không có đáp án luật', () {
      expect(
        LifeAssistant.answerDirectly('Kể cho tôi một câu chuyện cười', _data()),
        isNull,
      );
    });

    test('G02 hỏi thời tiết không có đáp án luật', () {
      expect(
        LifeAssistant.answerDirectly('Thời tiết hôm nay thế nào?', _data()),
        isNull,
      );
    });

    test('G03 yêu cầu dịch không có đáp án luật', () {
      expect(
        LifeAssistant.answerDirectly(
          'Dịch sang tiếng Anh: nộp báo cáo',
          _data(),
        ),
        isNull,
      );
    });

    test('G04 yêu cầu viết email không có đáp án luật', () {
      expect(
        LifeAssistant.answerDirectly(
          'Viết cho tôi một email xin nghỉ phép',
          _data(),
        ),
        isNull,
      );
    });

    test('G05 câu ngoài phạm vi trong chat trả về hướng dẫn, không bịa', () {
      final reply = ScheduleChat.reply(
        'Kể cho tôi một câu chuyện cười',
        _tasks,
        now: _now,
        data: _data(),
      );
      expect(reply.action, isNull);
      expect(reply.text, contains('Mình có thể giúp'));
    });
  });
}
