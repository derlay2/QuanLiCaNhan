import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/services/sync_service.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';

void main() {
  final now = DateTime(2026, 9, 27, 10);

  test('nhan so tien voi don vi k, tr, nghin, trieu', () {
    expect(ExpenseTextParser.parse('cà phê 35k').amount, 35000);
    expect(ExpenseTextParser.parse('lương 15tr').amount, 15000000);
    expect(ExpenseTextParser.parse('xăng 1tr2').amount, 1200000);
    expect(ExpenseTextParser.parse('tiền nhà 2,5 triệu').amount, 2500000);
    expect(ExpenseTextParser.parse('bánh mì 20 nghìn').amount, 20000);
    expect(ExpenseTextParser.parse('sách 150.000').amount, 150000);
    expect(ExpenseTextParser.parse('ăn trưa 45').amount, 45000);
    expect(ExpenseTextParser.parse('mua đồ').amount, isNull);
  });

  test('doan danh muc va loai thu chi', () {
    final coffee = ExpenseTextParser.parse('Cà phê sáng 35k');
    expect(coffee.isIncome, isFalse);
    expect(coffee.categoryId, 'food');
    expect(coffee.note, 'Cà phê sáng');

    // Gõ không dấu vẫn đoán đúng danh mục.
    expect(ExpenseTextParser.parse('Ca phe 35k').categoryId, 'food');

    final salary = ExpenseTextParser.parse('lương tháng 9 15tr');
    expect(salary.isIncome, isTrue);
    expect(salary.categoryId, 'salary');
    expect(salary.amount, 15000000);
    expect(salary.note, 'Lương tháng 9');

    expect(ExpenseTextParser.parse('grab đi làm 42k').categoryId, 'transport');
    expect(
      ExpenseTextParser.parse('xem phim 120k').categoryId,
      'entertainment',
    );
    expect(ExpenseTextParser.parse('mua sách 200k').categoryId, 'education');
    expect(ExpenseTextParser.parse('tiền điện 600k').categoryId, 'bills');
    expect(ExpenseTextParser.parse('linh tinh 10k').categoryId, isNull);
  });

  test('lương thực và thưởng thức là chi tiêu, không phải thu nhập', () {
    final food = ExpenseTextParser.parse('Lương thực 200k', now: now);
    expect(food.isIncome, isFalse);
    expect(food.amount, 200000);

    final meal = ExpenseTextParser.parse('Thưởng thức trà sữa 50k', now: now);
    expect(meal.isIncome, isFalse);
    expect(meal.amount, 50000);

    // Vẫn nhận đúng thu nhập thật.
    expect(ExpenseTextParser.parse('lương 15tr', now: now).isIncome, isTrue);
    expect(
      ExpenseTextParser.parse('thưởng tết 2tr', now: now).isIncome,
      isTrue,
    );
  });

  test('nhan ngay hom qua', () {
    final parsed = ExpenseTextParser.parse('ăn tối hôm qua 150k', now: now);
    expect(parsed.date, DateTime(2026, 9, 26));
    expect(parsed.note, 'Ăn tối');
  });

  test('dinh dang tien', () {
    expect(formatMoney(1234567), '1.234.567 đ');
    expect(formatMoney(-35000), '-35.000 đ');
    expect(formatMoney(500, withSign: true), '+500 đ');
    expect(formatMoneyShort(1500000), '1,5tr');
    expect(formatMoneyShort(35000), '35k');
  });

  test('chuyen khoan thu chi sang Firestore va doc lai', () {
    final expense = ExpenseModel(
      id: 'e1',
      amount: 35000,
      categoryId: 'food',
      date: DateTime(2026, 9, 27),
      createdAt: DateTime(2026, 9, 27, 8),
      note: 'Cà phê',
      updatedAt: DateTime(2026, 9, 27, 9),
    );
    final restored = SyncService.expenseFromMap(
      'e1',
      SyncService.expenseToMap(expense),
    );
    expect(restored.amount, 35000);
    expect(restored.isIncome, isFalse);
    expect(restored.categoryId, 'food');
    expect(restored.note, 'Cà phê');
    expect(restored.date, expense.date);
    expect(restored.updatedAt, expense.updatedAt);
  });
}
