import '../database/expense_db.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../services/settings_service.dart';
import '../utils/expense_options.dart';
import 'health_coach.dart';
import 'workout_scheduler.dart';

/// Dữ liệu mà trợ lý có thể đọc. Tách riêng để logic trả lời không phụ thuộc
/// vào Hive, nhờ đó có thể test.
class LifeData {
  const LifeData({
    required this.tasks,
    required this.expenses,
    required this.now,
    this.profile,
    this.monthlyBudget = 0,
  });

  final List<TaskModel> tasks;
  final List<ExpenseModel> expenses;
  final HealthProfile? profile;

  /// Ngân sách tháng, 0 nghĩa là chưa đặt.
  final int monthlyBudget;
  final DateTime now;

  /// Đọc dữ liệu hiện có trên máy tại thời điểm gọi.
  factory LifeData.load(List<TaskModel> tasks, {DateTime? now}) => LifeData(
    tasks: tasks,
    expenses: ExpenseDb.getAll(),
    profile: SettingsService.healthProfile,
    monthlyBudget: SettingsService.monthlyBudget,
    now: now ?? DateTime.now(),
  );
}

/// Số liệu tổng hợp về chi tiêu và sức khỏe, dùng cho widget và thống kê.
/// Mọi giá trị đều tính từ [LifeData] nên hai nơi luôn khớp nhau.
class LifeStats {
  const LifeStats({
    required this.monthSpent,
    required this.lastMonthSpent,
    required this.monthlyBudget,
    required this.workoutsThisWeek,
    required this.workoutsPlanned,
    this.topCategory,
    this.topCategoryAmount = 0,
    this.bmi,
    this.bmiLabel,
  });

  final int monthSpent;
  final int lastMonthSpent;
  final int monthlyBudget;

  /// Tên danh mục chi nhiều nhất trong tháng, `null` nếu chưa có khoản chi.
  final String? topCategory;
  final int topCategoryAmount;

  /// Số buổi tập đã xong từ đầu tuần (thứ Hai) đến nay.
  final int workoutsThisWeek;

  /// Số buổi tập mỗi tuần theo hồ sơ, 0 nếu chưa có hồ sơ.
  final int workoutsPlanned;

  /// BMI tham khảo. `null` khi chưa có hồ sơ hoặc người dùng dưới 18 tuổi.
  final double? bmi;
  final String? bmiLabel;

  static LifeStats compute(LifeData data) {
    final now = data.now;
    final lastMonth = now.month == 1
        ? DateTime(now.year - 1, 12)
        : DateTime(now.year, now.month - 1);

    final monthSpent = _spent(data.expenses, now);
    final lastMonthSpent = _spent(data.expenses, lastMonth);

    final totals = <String, int>{};
    for (final expense in data.expenses) {
      if (!expense.isIncome && _sameMonth(expense.date, now)) {
        totals[expense.categoryId] =
            (totals[expense.categoryId] ?? 0) + expense.amount;
      }
    }
    String? topLabel;
    var topAmount = 0;
    if (totals.isNotEmpty) {
      final top = totals.entries.reduce((a, b) => a.value >= b.value ? a : b);
      topLabel = expenseCategoryFor(top.key).label;
      topAmount = top.value;
    }

    final weekStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final workouts = data.tasks
        .where(
          (task) =>
              task.isCompleted &&
              task.title.startsWith(WorkoutSession.titlePrefix) &&
              task.completedAt != null &&
              !task.completedAt!.isBefore(weekStart),
        )
        .length;

    final profile = data.profile;
    final bmiLabel = profile == null
        ? null
        : HealthCoach.createPlan(profile).bmiLabel;

    return LifeStats(
      monthSpent: monthSpent,
      lastMonthSpent: lastMonthSpent,
      monthlyBudget: data.monthlyBudget,
      topCategory: topLabel,
      topCategoryAmount: topAmount,
      workoutsThisWeek: workouts,
      workoutsPlanned: profile?.daysPerWeek ?? 0,
      bmi: bmiLabel == null ? null : profile!.bmi,
      bmiLabel: bmiLabel,
    );
  }

  static int _spent(List<ExpenseModel> items, DateTime month) => items
      .where((e) => !e.isIncome && _sameMonth(e.date, month))
      .fold(0, (total, e) => total + e.amount);

  static bool _sameMonth(DateTime value, DateTime month) =>
      value.year == month.year && value.month == month.month;
}
