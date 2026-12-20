import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/home_widget_snapshot.dart';

TaskModel _task(String title, {DateTime? due, bool done = false}) => TaskModel(
  id: title,
  title: title,
  createdAt: DateTime(2026, 9, 1),
  dueDate: due,
  isCompleted: done,
);

void main() {
  // Chu nhat 06/09/2026, 10:00.
  final now = DateTime(2026, 9, 6, 10, 0);

  test('dem viec chua xong va viec qua han, bo viec da xong', () {
    final snapshot = HomeWidgetSnapshot.build([
      _task('Nop bao cao', due: DateTime(2026, 9, 4, 17)),
      _task('Hop nhom', due: DateTime(2026, 9, 7, 9)),
      _task('Da xong', due: DateTime(2026, 9, 5), done: true),
    ], now: now);

    expect(snapshot.openCount, 2);
    expect(snapshot.overdueCount, 1);
  });

  test('toi da bon dong, viec sap toi xep truoc', () {
    final snapshot = HomeWidgetSnapshot.build([
      for (var i = 1; i <= 5; i++)
        _task('Viec $i', due: DateTime(2026, 9, 6 + i, 8)),
    ], now: now);

    expect(snapshot.items, hasLength(4));
    expect(snapshot.items.first, startsWith('Viec 1 · 07/09 08:00'));
    expect(snapshot.nextDue, DateTime(2026, 9, 7, 8));
  });

  test('viec sap toi di truoc viec qua han', () {
    final snapshot = HomeWidgetSnapshot.build([
      _task('Qua han', due: DateTime(2026, 9, 4, 17)),
      _task('Sap toi', due: DateTime(2026, 9, 6, 15)),
    ], now: now);

    expect(snapshot.items.first, startsWith('Sap toi'));
    expect(snapshot.items.last, 'Qua han · quá hạn');
    expect(snapshot.nextDue, DateTime(2026, 9, 6, 15));
  });

  test('khong co viec con han thi nextDue la null', () {
    final snapshot = HomeWidgetSnapshot.build([
      _task('Qua han', due: DateTime(2026, 9, 4, 17)),
    ], now: now);

    expect(snapshot.nextDue, isNull);
    expect(snapshot.toJson()['nextDue'], 0);
  });

  test('viec qua han hien chu quá hạn thay vi gio', () {
    final snapshot = HomeWidgetSnapshot.build([
      _task('Nop bao cao', due: DateTime(2026, 9, 4, 17)),
    ], now: now);

    expect(snapshot.items.single, 'Nop bao cao · quá hạn');
  });

  test('ten qua dai bi cat va danh sach rong van hop le', () {
    final long = HomeWidgetSnapshot.build([
      _task('A' * 60, due: DateTime(2026, 9, 7, 8)),
    ], now: now);
    expect(long.items.single.length, lessThan(60));
    expect(long.items.single, endsWith('· 07/09 08:00'));

    final empty = HomeWidgetSnapshot.build(const [], now: now);
    expect(empty.openCount, 0);
    expect(empty.items, isEmpty);
    expect(empty.toJson(), {
      'count': 0,
      'overdue': 0,
      'items': <String>[],
      'finance': '',
      'health': '',
      'nextDue': 0,
    });
  });

  test('dong chi tieu va dong lich tap hom nay', () {
    // Thu Hai, de hom nay la ngay co lich tap.
    final snapshot = HomeWidgetSnapshot.build(
      const [],
      now: DateTime(2026, 9, 7, 10),
      expenses: [
        ExpenseModel(
          id: 'a',
          amount: 300000,
          categoryId: 'food',
          date: DateTime(2026, 9, 3),
          createdAt: DateTime(2026, 9, 3),
        ),
      ],
      monthlyBudget: 500000,
      profile: const HealthProfile(
        heightCm: 170,
        weightKg: 65,
        age: 30,
        gender: HealthGender.man,
      ),
    );

    expect(snapshot.finance, contains(formatMoney(300000)));
    expect(snapshot.finance, contains('còn ${formatMoney(200000)}'));
    expect(snapshot.health, startsWith('Hôm nay: '));
  });

  test('khong co chi tieu va chua co ho so thi hai dong de trong', () {
    final snapshot = HomeWidgetSnapshot.build([], now: now);

    expect(snapshot.finance, isEmpty);
    expect(snapshot.health, isEmpty);
  });
}
