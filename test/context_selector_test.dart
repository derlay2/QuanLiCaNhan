import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/context_selector.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(String id, String title, DateTime? due) => TaskModel(
  id: id,
  title: title,
  createdAt: DateTime(2026, 12, 1),
  dueDate: due,
);

void main() {
  final now = DateTime(2026, 12, 20, 8);
  final tasks = [
    _task('1', 'Họp nhóm', DateTime(2026, 12, 25, 10)),
    _task('2', 'Nộp báo cáo', DateTime(2026, 12, 21, 17)),
    _task('3', 'Đi chợ', DateTime(2026, 12, 20, 18)),
    _task('4', 'Trả nợ', DateTime(2026, 12, 10, 9)),
    _task('5', 'Việc không hạn', null),
    _task('6', 'Đọc sách', DateTime(2027, 1, 15, 9)),
    _task('7', 'Ngủ sớm', DateTime(2026, 12, 19, 22)),
  ];

  List<String> ids(String question) => ContextSelector.relevantTasks(
    question,
    tasks,
    now: now,
  ).map((t) => t.id).toList();

  group('chọn việc theo câu hỏi', () {
    test('khớp tên việc, không phân biệt dấu', () {
      expect(ids('Họp nhóm lúc mấy?'), ['1']);
      expect(ids('hop nhom lam gi'), ['1']);
    });

    test('hỏi việc quá hạn chỉ lấy việc đã trễ', () {
      expect(ids('Việc nào quá hạn?').toSet(), {'4', '7'});
    });

    test('hỏi hôm nay chỉ lấy việc đến hạn hôm nay', () {
      expect(ids('Hôm nay có việc gì?'), ['3']);
    });

    test('hỏi ngày mai chỉ lấy việc đến hạn ngày mai', () {
      expect(ids('Ngày mai có việc gì?'), ['2']);
    });

    test('tên việc có từ bị bỏ qua (chợ) vẫn khớp đúng việc', () {
      // "mai" cũng kéo thêm việc đến hạn ngày mai (Nộp báo cáo), nên chỉ kiểm tra có việc Đi chợ.
      expect(ids('dời đi chợ sang 9h mai'), contains('3'));
    });

    test('"mai" một mình vẫn được hiểu là ngày mai', () {
      expect(ids('mai có việc gì'), ['2']);
    });

    test('"bị trễ" được hiểu là việc quá hạn', () {
      expect(ids('việc nào bị trễ').toSet(), {'4', '7'});
    });

    test('câu chung chung lấy tối đa số việc ưu tiên', () {
      final result = ids('Nên làm gì trước?');
      expect(result.length, lessThanOrEqualTo(ContextSelector.fallbackTasks));
      expect(result, isNotEmpty);
    });

    test('không bao giờ vượt quá số việc tối đa', () {
      final many = [
        for (var i = 0; i < 20; i++) _task('x$i', 'Việc giống nhau', now),
      ];
      final result = ContextSelector.relevantTasks(
        'Việc giống nhau là gì?',
        many,
        now: now,
      );
      expect(result.length, ContextSelector.maxTasks);
    });
  });

  group('nhận diện loại câu hỏi', () {
    test('chi tiêu được nhận diện, nhưng không nhầm với "chia"', () {
      expect(
        ContextSelector.wantsFinance('Tháng này tôi đã chi bao nhiêu?'),
        isTrue,
      );
      expect(ContextSelector.wantsFinance('Chia việc này thế nào?'), isFalse);
    });

    test('sức khỏe được nhận diện', () {
      expect(ContextSelector.wantsHealth('BMI của tôi là bao nhiêu?'), isTrue);
      expect(ContextSelector.wantsHealth('Họp nhóm lúc mấy?'), isFalse);
    });

    test('"bài tập" không bị nhầm là tập luyện', () {
      expect(ContextSelector.wantsHealth('nộp bài tập lúc mấy?'), isFalse);
      expect(ContextSelector.wantsHealth('hôm nay tôi tập gym'), isTrue);
    });
  });

  group('ngữ cảnh gửi cho model', () {
    final data = LifeData(
      tasks: tasks,
      expenses: const <ExpenseModel>[],
      now: now,
    );

    test('câu về việc không kèm phần chi tiêu hay sức khỏe', () {
      final context = LifeAssistant.contextFor(data, 'Họp nhóm lúc mấy?');
      expect(context, contains('Họp nhóm'));
      expect(context, isNot(contains('Chi tiêu')));
      expect(context, isNot(contains('Sức khỏe')));
      expect(context, isNot(contains('Đọc sách')));
    });

    test('câu về chi tiêu kèm số liệu chi tiêu', () {
      final context = LifeAssistant.contextFor(
        data,
        'Tháng này tôi đã chi bao nhiêu?',
      );
      expect(context, contains('Chi tiêu tháng này'));
    });

    test('không có việc khớp thì ghi rõ là không có', () {
      final empty = LifeData(
        tasks: const <TaskModel>[],
        expenses: const <ExpenseModel>[],
        now: now,
      );
      expect(
        LifeAssistant.contextFor(empty, 'Họp nhóm lúc mấy?'),
        contains('không có việc nào'),
      );
    });
  });
}
