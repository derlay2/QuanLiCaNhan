import '../models/task_model.dart';
import 'health_coach.dart';
import 'late_risk.dart';
import 'life_data.dart';
import 'spending_forecast.dart';
import 'workout_scheduler.dart';

/// Công việc, tiền và sức khỏe của hôm nay trong một chỗ. Mọi con số do code
/// tính, không qua mô hình ngôn ngữ, nên hiện ngay và không bịa.
class TodayOverview {
  const TodayOverview({
    required this.done,
    required this.total,
    required this.spentToday,
    required this.hasBudget,
    required this.canSpend,
    required this.upcomingCosts,
    required this.workout,
    required this.plannedActivity,
    required this.hasHealthProfile,
    required this.risky,
  });

  final int done;
  final int total;

  /// Tổng chi ghi cho hôm nay.
  final int spentToday;
  final bool hasBudget;

  /// Số tiền còn nên chi hôm nay để không vượt ngân sách tháng, đã chừa khoản cố
  /// định chưa trả. Âm là đã chi quá mức đó. `null` khi chưa đặt ngân sách.
  final int? canSpend;

  /// Khoản cố định tháng này chưa trả, app chừa tiền cho các khoản này.
  final List<FixedCost> upcomingCosts;

  int get reserved => upcomingCosts.fold(0, (sum, cost) => sum + cost.amount);

  /// Buổi tập đã xếp cho hôm nay.
  final TaskModel? workout;

  /// Hoạt động theo lộ trình khi chưa xếp giờ. `null` là ngày nghỉ hoặc chưa có
  /// hồ sơ.
  final String? plannedActivity;
  final bool hasHealthProfile;

  /// Việc sắp tới dễ trễ nhất theo mô hình học từ lịch sử.
  final (TaskModel, LateRisk)? risky;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  factory TodayOverview.of(LifeData data, {LateRiskModel? lateModel}) {
    final now = data.now;
    final today = [
      for (final task in data.tasks)
        if (task.dueDate case final due? when _sameDay(due, now)) task,
    ];
    final workouts = [
      for (final task in today)
        if (task.title.startsWith(WorkoutSession.titlePrefix)) task,
    ]..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final open = workouts.where((task) => !task.isCompleted);

    final profile = data.profile;
    final planned = profile == null
        ? null
        : HealthCoach.createPlan(profile).days[now.weekday - 1];

    (TaskModel, LateRisk)? risky;
    if (lateModel != null) {
      for (final task in data.tasks) {
        final due = task.dueDate;
        if (due == null ||
            !due.isAfter(now) ||
            due.difference(now).inDays > 6) {
          continue;
        }
        final risk = lateModel.riskOf(task);
        if (risk != null &&
            risk.probability >= LateRiskModel.warnFrom &&
            (risky == null || risk.probability > risky.$2.probability)) {
          risky = (task, risk);
        }
      }
    }

    final forecast = SpendingForecast.of(data.expenses, now);
    return TodayOverview(
      done: today.where((task) => task.isCompleted).length,
      total: today.length,
      spentToday: data.expenses
          .where((e) => !e.isIncome && _sameDay(e.date, now))
          .fold(0, (sum, e) => sum + e.amount),
      hasBudget: data.monthlyBudget > 0,
      canSpend: data.monthlyBudget <= 0
          ? null
          : forecast.leftToday(data.monthlyBudget),
      upcomingCosts: forecast.upcoming,
      workout: open.firstOrNull ?? workouts.lastOrNull,
      plannedActivity: planned == null || planned.isRest
          ? null
          : planned.activity,
      hasHealthProfile: profile != null,
      risky: risky,
    );
  }
}
