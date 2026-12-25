import '../ai/health_coach.dart';
import '../ai/life_data.dart';
import '../ai/task_advisor.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/priority_algorithm.dart';

/// Dữ liệu hiển thị trên widget màn hình chính. Được ghi thành JSON để widget
/// Android đọc mà không cần mở ứng dụng.
class HomeWidgetSnapshot {
  const HomeWidgetSnapshot({
    required this.openCount,
    required this.overdueCount,
    required this.items,
    this.finance = '',
    this.health = '',
    this.nextDue,
  });

  /// Hạn của việc sắp tới đầu tiên (chưa quá hạn), để widget đếm ngược. `null`
  /// nếu không có việc nào còn hạn trong tương lai.
  final DateTime? nextDue;

  /// Số công việc chưa xong.
  final int openCount;

  /// Số công việc chưa xong đã quá hạn.
  final int overdueCount;

  /// Tối đa [maxItems] dòng, theo thứ tự ưu tiên của [TaskAdvisor].
  final List<String> items;

  /// Dòng chi tiêu tháng, rỗng nếu chưa có khoản chi hay ngân sách.
  final String finance;

  /// Dòng lịch tập hôm nay, rỗng nếu chưa có hồ sơ sức khỏe.
  final String health;

  static const maxItems = 4;
  static const _maxTitleLength = 40;

  factory HomeWidgetSnapshot.build(
    List<TaskModel> tasks, {
    DateTime? now,
    List<ExpenseModel> expenses = const [],
    HealthProfile? profile,
    int monthlyBudget = 0,
  }) {
    return HomeWidgetSnapshot.fromData(
      LifeData(
        tasks: tasks,
        expenses: expenses,
        profile: profile,
        monthlyBudget: monthlyBudget,
        now: now ?? DateTime.now(),
      ),
    );
  }

  /// Dựng bản chụp từ dữ liệu đã đọc sẵn (công việc, chi tiêu, hồ sơ, ngân sách).
  ///
  /// [hideDetails] dùng khi bật khóa ứng dụng: widget nằm ngoài lớp khóa nên chỉ
  /// được hiện số việc, không hiện tên việc, số tiền hay lịch tập.
  factory HomeWidgetSnapshot.fromData(
    LifeData data, {
    bool hideDetails = false,
  }) {
    final now = data.now;
    final ranked = TaskAdvisor.rank(data.tasks);
    final overdue = ranked
        .where(
          (task) =>
              PriorityAlgorithm.statusFor(task, now: now) ==
              PriorityStatus.overdue,
        )
        .length;
    final stats = LifeStats.compute(data);

    final upcoming = _upcomingFirst(ranked, now);
    final shown = upcoming.take(maxItems).toList();
    DateTime? nextDue;
    for (final task in upcoming) {
      final due = task.dueDate;
      if (due != null && !due.isBefore(now)) {
        nextDue = due;
        break;
      }
    }

    return HomeWidgetSnapshot(
      openCount: ranked.length,
      overdueCount: overdue,
      items: hideDetails
          ? const ['Mở ứng dụng để xem chi tiết']
          : [for (final task in shown) _line(task, now)],
      finance: hideDetails ? '' : _financeLine(data, stats),
      health: hideDetails ? '' : _healthLine(data),
      nextDue: nextDue,
    );
  }

  /// Sắp xếp để việc sắp tới lên trước: có hạn trong tương lai (gần nhất trước),
  /// rồi việc quá hạn, rồi việc không có hạn theo thứ tự ưu tiên.
  static List<TaskModel> _upcomingFirst(List<TaskModel> ranked, DateTime now) {
    final future =
        ranked
            .where((t) => t.dueDate != null && !t.dueDate!.isBefore(now))
            .toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final overdue =
        ranked
            .where((t) => t.dueDate != null && t.dueDate!.isBefore(now))
            .toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final undated = ranked.where((t) => t.dueDate == null);
    return [...future, ...overdue, ...undated];
  }

  Map<String, Object> toJson() => {
    'count': openCount,
    'overdue': overdueCount,
    'items': items,
    'finance': finance,
    'health': health,
    // Epoch milli của hạn việc sắp tới, 0 nếu không có.
    'nextDue': nextDue?.millisecondsSinceEpoch ?? 0,
  };

  static String _financeLine(LifeData data, LifeStats stats) {
    if (data.expenses.isEmpty && data.monthlyBudget <= 0) {
      return '';
    }
    final budget = data.monthlyBudget;
    if (budget <= 0) {
      return 'Chi tháng này ${formatMoney(stats.monthSpent)}';
    }
    final remaining = budget - stats.monthSpent;
    return remaining >= 0
        ? 'Chi tháng này ${formatMoney(stats.monthSpent)} · còn ${formatMoney(remaining)}'
        : 'Chi tháng này ${formatMoney(stats.monthSpent)} · vượt ${formatMoney(-remaining)}';
  }

  static String _healthLine(LifeData data) {
    final profile = data.profile;
    if (profile == null) {
      return '';
    }
    final today = HealthCoach.createPlan(profile).days[data.now.weekday - 1];
    return today.isRest
        ? 'Hôm nay nghỉ tập'
        : 'Hôm nay: ${today.activity} (${profile.sessionMinutes} phút)';
  }

  static String _line(TaskModel task, DateTime now) {
    final title = task.title.trim().length > _maxTitleLength
        ? '${task.title.trim().substring(0, _maxTitleLength)}…'
        : task.title.trim();
    final due = task.dueDate;
    if (due == null) {
      return title;
    }
    final status = PriorityAlgorithm.statusFor(task, now: now);
    final when = status == PriorityStatus.overdue
        ? 'quá hạn'
        : '${_two(due.day)}/${_two(due.month)} ${_two(due.hour)}:${_two(due.minute)}';
    return '$title · $when';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}
