import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';

ExpenseModel _expense(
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
  // Thu Hai 07/09/2026, 10:00.
  final now = DateTime(2026, 9, 7, 10, 0);
  final expenses = [
    _expense('a', 50000, 'food', DateTime(2026, 9, 7, 8)),
    _expense('b', 30000, 'transport', DateTime(2026, 9, 2)),
    _expense('c', 200000, 'shopping', DateTime(2026, 9, 5)),
    _expense('d', 10000000, 'salary', DateTime(2026, 9, 1), income: true),
    _expense('old', 999000, 'food', DateTime(2026, 8, 20)),
  ];
  const profile = HealthProfile(
    heightCm: 170,
    weightKg: 65,
    age: 30,
    gender: HealthGender.man,
  );

  LifeData data({
    List<ExpenseModel>? items,
    int budget = 0,
    HealthProfile? health,
  }) => LifeData(
    tasks: const [],
    expenses: items ?? expenses,
    now: now,
    monthlyBudget: budget,
    profile: health,
  );

  test('tong chi tieu thang va danh muc chi nhieu nhat', () {
    final answer = LifeAssistant.answerDirectly(
      'Tháng này tôi đã chi bao nhiêu?',
      data(),
    );

    expect(
      answer,
      'Tháng này bạn đã chi ${formatMoney(280000)}. '
      'Nhiều nhất là ${expenseCategoryFor('shopping').label} '
      '(${formatMoney(200000)}).',
    );
  });

  test('chi tieu hom nay chi tinh khoan trong ngay', () {
    final answer = LifeAssistant.answerDirectly(
      'hôm nay tiêu bao nhiêu',
      data(),
    );

    expect(answer, 'Hôm nay bạn đã chi ${formatMoney(50000)}.');
  });

  test('thu nhap thang', () {
    final answer = LifeAssistant.answerDirectly('thu nhập tháng này', data());

    expect(answer, 'Tháng này ghi nhận thu nhập ${formatMoney(10000000)}.');
  });

  test('ngan sach con lai va vuot ngan sach', () {
    final left = LifeAssistant.answerDirectly(
      'ngân sách còn lại bao nhiêu',
      data(budget: 500000),
    );
    expect(left, contains(formatMoney(220000)));

    final over = LifeAssistant.answerDirectly(
      'ngân sách còn lại bao nhiêu',
      data(budget: 100000),
    );
    expect(over, contains('vượt ${formatMoney(180000)}'));

    final unset = LifeAssistant.answerDirectly(
      'ngân sách còn lại bao nhiêu',
      data(),
    );
    expect(unset, contains('chưa đặt ngân sách'));
  });

  test('bmi khi co va chua co ho so', () {
    expect(
      LifeAssistant.answerDirectly('BMI của tôi là bao nhiêu?', data()),
      contains('chưa có hồ sơ sức khỏe'),
    );
    expect(
      LifeAssistant.answerDirectly(
        'BMI của tôi là bao nhiêu?',
        data(health: profile),
      ),
      startsWith('BMI tham khảo của bạn là 22.5'),
    );
  });

  test('hom nay tap gi theo lich tap', () {
    final plan = HealthCoach.createPlan(profile);
    final answer = LifeAssistant.answerDirectly(
      'Hôm nay tôi tập gì?',
      data(health: profile),
    );

    expect(answer, 'Hôm nay: ${plan.days[0].activity} (30 phút).');
  });

  test('cau hoi ve cong viec van di qua tro ly cong viec', () {
    expect(
      LifeAssistant.answerDirectly('hôm nay có việc gì', data()),
      'Hôm nay không có công việc nào đến hạn.',
    );
  });

  test('cau khong khop tra ve null de chuyen cho model', () {
    expect(
      LifeAssistant.answerDirectly('Kể tôi nghe một câu chuyện', data()),
      isNull,
    );
  });

  test('ngu canh cho model co ca chi tieu va suc khoe', () {
    final context = LifeAssistant.contextFor(
      data(budget: 500000, health: profile),
      'chi tiêu tháng này và tập luyện thế nào',
    );

    expect(context, contains('Chi tiêu tháng này: ${formatMoney(280000)}'));
    expect(context, contains('Ngân sách tháng: ${formatMoney(500000)}'));
    expect(context, contains('Sức khỏe:'));
  });

  test('ngu canh chi tieu co so thang truoc, thu nhap, con lai va top 3', () {
    final context = LifeAssistant.financeContext(data(budget: 500000));

    expect(context, contains('Chi tiêu tháng này: ${formatMoney(280000)}.'));
    expect(context, contains('Chi tiêu tháng trước: ${formatMoney(999000)}.'));
    expect(context, contains('Thu nhập tháng này: ${formatMoney(10000000)}.'));
    expect(context, contains('Chi hôm nay: ${formatMoney(50000)}.'));
    expect(
      context,
      contains(
        'Ngân sách tháng: ${formatMoney(500000)}, còn lại ${formatMoney(220000)}.',
      ),
    );
    expect(
      context,
      contains(
        'Chi nhiều nhất: ${expenseCategoryFor('shopping').label} ${formatMoney(200000)}, '
        '${expenseCategoryFor('food').label} ${formatMoney(50000)}, '
        '${expenseCategoryFor('transport').label} ${formatMoney(30000)}.',
      ),
    );
  });

  test('ngu canh chi tieu bao vuot ngan sach va khi chua dat ngan sach', () {
    final over = LifeAssistant.financeContext(data(budget: 100000));
    expect(over, contains('vượt ${formatMoney(180000)}.'));

    final none = LifeAssistant.financeContext(data());
    expect(none, contains('Chưa đặt ngân sách tháng.'));
  });

  test('ngu canh suc khoe co BMI, so buoi tap va lich hom nay', () {
    final context = LifeAssistant.healthContext(data(health: profile));

    expect(
      context,
      contains('BMI tham khảo: ${profile.bmi.toStringAsFixed(1)} ('),
    );
    expect(context, contains('Buổi tập tuần này: 0/'));
    expect(context, contains('Hôm nay:'));
  });

  test('ngu canh suc khoe khi chua co ho so', () {
    expect(LifeAssistant.healthContext(data()), 'Sức khỏe: chưa có hồ sơ.');
  });
}
