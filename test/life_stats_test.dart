import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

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

TaskModel _workout(String id, DateTime completedAt) => TaskModel(
  id: id,
  title: 'Tập luyện: Đi bộ',
  createdAt: completedAt,
  isCompleted: true,
  completedAt: completedAt,
);

void main() {
  // Thu Hai 07/09/2026, 10:00. Tuan bat dau tu Thu Hai 07/09.
  final now = DateTime(2026, 9, 7, 10, 0);
  const adult = HealthProfile(
    heightCm: 170,
    weightKg: 65,
    age: 30,
    gender: HealthGender.man,
    daysPerWeek: 4,
  );

  test('tong chi thang nay, thang truoc, danh muc chi nhieu nhat', () {
    final stats = LifeStats.compute(
      LifeData(
        tasks: const [],
        now: now,
        expenses: [
          _expense('a', 50000, 'food', DateTime(2026, 9, 7)),
          _expense('b', 200000, 'shopping', DateTime(2026, 9, 5)),
          _expense('c', 400000, 'bills', DateTime(2026, 8, 20)),
          _expense('d', 10000000, 'salary', DateTime(2026, 9, 1), income: true),
        ],
      ),
    );

    expect(stats.monthSpent, 250000);
    expect(stats.lastMonthSpent, 400000);
    expect(stats.topCategory, isNotNull);
    expect(stats.topCategoryAmount, 200000);
  });

  test('chua co khoan chi thi khong co danh muc', () {
    final stats = LifeStats.compute(
      LifeData(tasks: const [], expenses: const [], now: now),
    );

    expect(stats.monthSpent, 0);
    expect(stats.topCategory, isNull);
  });

  test('chi dem buoi tap hoan thanh tu thu Hai cua tuan nay', () {
    final stats = LifeStats.compute(
      LifeData(
        expenses: const [],
        tasks: [
          _workout('w1', DateTime(2026, 9, 7, 8)),
          _workout('w2', DateTime(2026, 9, 6, 20)), // Chu Nhat tuan truoc
          TaskModel(
            id: 'other',
            title: 'Nop bao cao',
            createdAt: now,
            isCompleted: true,
            completedAt: DateTime(2026, 9, 7, 9),
          ),
        ],
        now: now,
        profile: adult,
      ),
    );

    expect(stats.workoutsThisWeek, 1);
    expect(stats.workoutsPlanned, 4);
  });

  test('BMI chi hien voi nguoi lon, nguoi duoi 18 tuoi khong co BMI', () {
    final adultStats = LifeStats.compute(
      LifeData(tasks: const [], expenses: const [], now: now, profile: adult),
    );
    expect(adultStats.bmi, closeTo(22.5, 0.1));
    expect(adultStats.bmiLabel, isNotNull);

    final minorStats = LifeStats.compute(
      LifeData(
        tasks: const [],
        expenses: const [],
        now: now,
        profile: const HealthProfile(
          heightCm: 160,
          weightKg: 50,
          age: 16,
          gender: HealthGender.woman,
        ),
      ),
    );
    expect(minorStats.bmi, isNull);
  });

  test('chua co ho so thi buoi tap ke hoach bang 0', () {
    final stats = LifeStats.compute(
      LifeData(tasks: const [], expenses: const [], now: now),
    );

    expect(stats.workoutsPlanned, 0);
    expect(stats.bmi, isNull);
  });
}
