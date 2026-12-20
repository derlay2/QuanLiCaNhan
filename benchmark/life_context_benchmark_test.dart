// Đo việc ngữ cảnh chi tiêu và sức khỏe có chứa số liệu cần thiết cho từng câu hỏi.
// Chạy: flutter test benchmark/life_context_benchmark_test.dart
//
// Mỗi câu có danh sách đoạn văn bản phải xuất hiện trong ngữ cảnh gửi cho model.
// Đáp án tính bằng tay từ cùng một dữ liệu mẫu. Đây chỉ đo ngữ cảnh, không đo câu trả lời của model.

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';

ExpenseModel _e(
  String id,
  int amount,
  String categoryId,
  DateTime date, {
  bool income = false,
}) => ExpenseModel(
  id: id,
  amount: amount,
  categoryId: categoryId,
  date: date,
  createdAt: date,
  isIncome: income,
);

void main() {
  // Thứ Hai 07/09/2026, 10:00. Tháng này chi 280.000, tháng trước chi 999.000, thu nhập 10.000.000.
  final now = DateTime(2026, 9, 7, 10, 0);
  final expenses = [
    _e('a', 50000, 'food', DateTime(2026, 9, 7, 8)),
    _e('b', 30000, 'transport', DateTime(2026, 9, 2)),
    _e('c', 200000, 'shopping', DateTime(2026, 9, 5)),
    _e('d', 10000000, 'salary', DateTime(2026, 9, 1), income: true),
    _e('old', 999000, 'food', DateTime(2026, 8, 20)),
  ];
  const profile = HealthProfile(
    heightCm: 170,
    weightKg: 65,
    age: 30,
    gender: HealthGender.man,
  );
  final data = LifeData(
    tasks: const [],
    expenses: expenses,
    now: now,
    monthlyBudget: 500000,
    profile: profile,
  );

  String m(int v) => formatMoney(v);

  // Câu hỏi và các đoạn phải có trong ngữ cảnh.
  final cases = <(String, List<String>)>[
    (
      'tháng này tôi tiêu bao nhiêu?',
      ['Chi tiêu tháng này: ${m(280000)}'],
    ),
    (
      'tôi đã chi bao nhiêu tháng này',
      ['Chi tiêu tháng này: ${m(280000)}'],
    ),
    (
      'chi tiêu hôm nay của tôi',
      ['Chi hôm nay: ${m(50000)}'],
    ),
    (
      'tháng trước tôi chi bao nhiêu',
      ['Chi tiêu tháng trước: ${m(999000)}'],
    ),
    (
      'còn bao nhiêu ngân sách',
      ['còn lại ${m(220000)}'],
    ),
    (
      'tôi có vượt ngân sách không',
      ['còn lại ${m(220000)}'],
    ),
    (
      'thu nhập tháng này',
      ['Thu nhập tháng này: ${m(10000000)}'],
    ),
    (
      'tiền đi đâu nhiều nhất',
      ['Chi nhiều nhất: ${expenseCategoryFor('shopping').label} ${m(200000)}'],
    ),
    (
      'tôi còn lại bao nhiêu tiền',
      ['Ngân sách tháng: ${m(500000)}'],
    ),
    (
      'chi tiêu tuần này thế nào',
      ['Chi tiêu tháng này: ${m(280000)}'],
    ),
    (
      'bmi của tôi là bao nhiêu',
      ['BMI tham khảo: ${profile.bmi.toStringAsFixed(1)}'],
    ),
    (
      'chỉ số sức khỏe của tôi',
      ['BMI tham khảo: ${profile.bmi.toStringAsFixed(1)}', 'Sức khỏe:'],
    ),
    (
      'tuần này tôi đã tập mấy buổi',
      ['Buổi tập tuần này: 0/'],
    ),
    (
      'hôm nay tôi tập gì',
      ['Hôm nay:'],
    ),
    (
      'tôi tập luyện thế nào',
      ['Sức khỏe:', 'Buổi tập tuần này:'],
    ),
    (
      'calo của tôi',
      ['Sức khỏe:'],
    ),
  ];

  test('ngữ cảnh chi tiêu và sức khỏe có đủ số liệu cho từng câu hỏi', () {
    var passed = 0;
    final misses = <String>[];
    for (final (question, expected) in cases) {
      final context = LifeAssistant.contextFor(data, question);
      final missing = expected.where((s) => !context.contains(s)).toList();
      if (missing.isEmpty) {
        passed++;
      } else {
        misses.add('"$question" thiếu: ${missing.join(' | ')}');
      }
    }

    // ignore: avoid_print
    print('KẾT QUẢ NGỮ CẢNH CHI TIÊU VÀ SỨC KHỎE: $passed/${cases.length} câu đủ số liệu.');
    for (final line in misses) {
      // ignore: avoid_print
      print(line);
    }
    expect(passed, cases.length, reason: misses.join('\n'));
  });
}
