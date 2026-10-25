import '../models/task_model.dart';

class DailyCount {
  const DailyCount(this.day, this.count);

  final DateTime day;
  final int count;
}

class TaskStats {
  TaskStats._();

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Ngày hoàn thành của các công việc có ghi nhận thời gian hoàn thành.
  static Iterable<DateTime> _completionDays(Iterable<TaskModel> tasks) => tasks
      .where((task) => task.isCompleted && task.completedAt != null)
      .map((task) => _dateOnly(task.completedAt!));

  /// Số việc hoàn thành trong [days] ngày gần nhất, ngày cũ nhất đứng đầu.
  static List<DailyCount> completedPerDay(
    Iterable<TaskModel> tasks, {
    int days = 7,
    DateTime? now,
  }) {
    final today = _dateOnly(now ?? DateTime.now());
    final counts = <DateTime, int>{};
    for (final day in _completionDays(tasks)) {
      counts.update(day, (count) => count + 1, ifAbsent: () => 1);
    }
    return [
      for (var i = days - 1; i >= 0; i--)
        DailyCount(
          DateTime(today.year, today.month, today.day - i),
          counts[DateTime(today.year, today.month, today.day - i)] ?? 0,
        ),
    ];
  }

  /// Số việc hoàn thành từ thứ Hai tuần này.
  static int completedThisWeek(Iterable<TaskModel> tasks, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final monday = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - DateTime.monday),
    );
    return _completionDays(tasks).where((day) => !day.isBefore(monday)).length;
  }

  /// Số ngày liên tiếp (tính đến hôm nay) có ít nhất một việc hoàn thành.
  /// Nếu hôm nay chưa hoàn thành việc nào, chuỗi tính đến hôm qua vẫn được giữ.
  static int currentStreak(Iterable<TaskModel> tasks, {DateTime? now}) {
    final days = _completionDays(tasks).toSet();
    final today = _dateOnly(now ?? DateTime.now());
    var day = days.contains(today)
        ? today
        : DateTime(today.year, today.month, today.day - 1);
    var streak = 0;
    while (days.contains(day)) {
      streak++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return streak;
  }

  static int longestStreak(Iterable<TaskModel> tasks) {
    final days = _completionDays(tasks).toSet().toList()..sort();
    var longest = 0;
    var current = 0;
    DateTime? previous;
    for (final day in days) {
      final isNextDay =
          previous != null &&
          DateTime(previous.year, previous.month, previous.day + 1) == day;
      current = isNextDay ? current + 1 : 1;
      if (current > longest) {
        longest = current;
      }
      previous = day;
    }
    return longest;
  }
}
