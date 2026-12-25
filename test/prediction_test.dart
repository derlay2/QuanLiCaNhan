import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/habit_engine.dart';
import 'package:quan_ly_ca_nhan/ai/late_risk.dart';
import 'package:quan_ly_ca_nhan/ai/spending_forecast.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/ai/task_breakdown.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

void main() {
  final now = DateTime(2026, 12, 20, 9);

  TaskModel task(int i, {required String category, bool? late, DateTime? due}) {
    final deadline = due ?? DateTime(2026, 9, 1, 15).add(Duration(days: i * 2));
    return TaskModel(
      id: '$i',
      title: 'Việc $i',
      createdAt: deadline.subtract(const Duration(days: 3)),
      dueDate: deadline,
      categoryId: category,
      isCompleted: late != null,
      completedAt: late == null
          ? null
          : deadline.add(Duration(hours: late ? 5 : -5)),
    );
  }

  /// Người này luôn trễ việc học, luôn đúng hạn việc khác.
  List<TaskModel> studyIsLate(int count) => [
    for (var i = 0; i < count; i++)
      task(i, category: i.isEven ? 'study' : 'work', late: i.isEven),
  ];

  group('Dự đoán trễ hạn', () {
    final study = task(900, category: 'study', due: DateTime(2026, 12, 22, 15));
    final work = task(901, category: 'work', due: DateTime(2026, 12, 23, 15));

    test('học được nhóm việc hay trễ và nêu lý do bằng số thật', () {
      final all = [...studyIsLate(40), study, work];
      final model = LateRiskModel.train(all, now)!;
      final risk = model.riskOf(study)!;
      expect(risk.probability, greaterThan(0.7));
      expect(risk.reason, '20/20 việc nhóm Học tập trước đây bị trễ');
      expect(model.riskOf(work)!.probability, lessThan(0.3));
    });

    test('ít dữ liệu hoặc chưa từng trễ thì không đoán', () {
      expect(LateRiskModel.train(studyIsLate(20), now), isNull);
      expect(
        LateRiskModel.train([
          for (var i = 0; i < 40; i++) task(i, category: 'work', late: false),
        ], now),
        isNull,
      );
    });

    test('hiện thành gợi ý, chỉ cho việc trong 7 ngày tới', () {
      final far = task(902, category: 'study', due: DateTime(2027, 1, 20, 15));
      final result = HabitEngine.taskSuggestions(
        HabitInput(now: now, tasks: [...studyIsLate(40), study, work, far]),
      ).where((s) => s.type == SuggestionType.lateRisk);
      expect(result.map((s) => s.id), ['late_risk:900']);
    });
  });

  group('Dự báo chi tiêu', () {
    ExpenseModel spend(
      DateTime date,
      int amount,
      String category,
      String note,
    ) => ExpenseModel(
      id: '$date$note',
      amount: amount,
      categoryId: category,
      date: date,
      createdAt: date,
      note: note,
    );

    List<ExpenseModel> month(int m, {int days = 30, bool rent = true}) => [
      if (rent)
        spend(DateTime(2026, m, 2), 3000000, 'bills', 'Tiền trọ tháng $m'),
      for (var d = 1; d <= days; d++)
        spend(DateTime(2026, m, d), 100000, 'food', 'Ăn uống'),
    ];

    test('tiền trọ trả đầu tháng không bị nhân lên theo ngày', () {
      final all = [...month(10), ...month(11), ...month(12, days: 10)];
      final forecast = SpendingForecast.of(all, DateTime(2026, 12, 10));
      // Thực tế: 3 triệu tiền trọ + 31 ngày x 100k. Nhân đều sẽ ra 12,4 triệu.
      expect(forecast.total, closeTo(6100000, 100000));
      expect(forecast.upcomingFixed, 0);
    });

    test('khoản cố định chưa trả vẫn được tính', () {
      final all = [
        ...month(10),
        ...month(11),
        ...month(12, days: 10, rent: false),
      ];
      final forecast = SpendingForecast.of(all, DateTime(2026, 12, 10));
      expect(forecast.upcomingFixed, 3000000);
      expect(forecast.total, closeTo(6100000, 100000));
    });

    test('chưa có tháng trước thì tính theo mức hiện tại', () {
      final forecast = SpendingForecast.of(
        month(12, days: 10, rent: false),
        DateTime(2026, 12, 10),
      );
      expect(forecast.total, 3100000);
    });
  });

  group('AI chia nhỏ việc', () {
    List<String> parse(String raw) =>
        TaskBreakdown.parse(raw, title: 'Làm đồ án');

    test('bỏ số thứ tự, dấu đầu dòng và dòng mở đầu', () {
      expect(
        parse(
          'Các bước như sau:\n1. Chọn đề tài\n- **Tìm tài liệu**.\n3) viết đề cương',
        ),
        ['Chọn đề tài', 'Tìm tài liệu', 'Viết đề cương'],
      );
    });

    test('bỏ bước bịa số liệu, lạ chữ, trùng và chép lại tên việc', () {
      expect(
        parse(
          'Làm đồ án\nChọn đề tài\nchọn đề tài\nNộp trước 15/12\n'
          'Trả 500k phí in\n写报告\nViết báo cáo',
        ),
        ['Chọn đề tài', 'Viết báo cáo'],
      );
    });

    test('nhận mọi kiểu đánh số mà mô hình thật đã viết ra', () {
      // Lấy từ đầu ra thật của mô hình trên máy ảo ngày 25/12/2026.
      expect(
        parse('"Bước 1": Xác định trọng tâm.\n"Bước 2": Phân tích dữ liệu.'),
        ['Xác định trọng tâm', 'Phân tích dữ liệu'],
      );
      expect(
        parse(
          '-> Bước 1: Tìm lỗi sai.\n-> Làm lại bài khó\n# Tiêu đề\n+ Ôn kỹ',
        ),
        ['Tìm lỗi sai', 'Làm lại bài khó', 'Ôn kỹ'],
      );
    });

    test('bỏ thời hạn mô hình tự đặt, giữ phần việc', () {
      expect(
        parse(
          '- Xây dựng kế hoạch\n- Trong 2 tuần, thiết kế giao diện\n'
          '- Trong 1 tuần, test và debug',
        ),
        ['Xây dựng kế hoạch', 'Thiết kế giao diện', 'Test và debug'],
      );
    });

    test('bỏ bước chép nguyên từ ví dụ trong lời nhắc', () {
      final prompt = TaskBreakdown.promptFor('Tổ chức sinh nhật mẹ', '');
      final copied = RegExp(
        r'^- .+$',
        multiLine: true,
      ).allMatches(prompt).map((m) => m.group(0)!).join('\n');
      expect(copied, isNotEmpty);
      expect(parse(copied), isEmpty);
    });

    test('không đủ hai bước dùng được thì trả về rỗng', () {
      expect(parse('Chọn đề tài'), isEmpty);
      expect(parse(''), isEmpty);
    });
  });
}
