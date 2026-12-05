import '../models/task_model.dart';
import 'health_coach.dart';

/// Một buổi tập cụ thể trong tuần tới, đã gắn ngày giờ.
class WorkoutSession {
  const WorkoutSession({
    required this.start,
    required this.end,
    required this.activity,
    this.conflicts = const [],
    this.alreadyAdded = false,
  });

  final DateTime start;
  final DateTime end;
  final String activity;

  /// Các công việc chưa xong có hạn chót nằm trong khoảng tập.
  final List<TaskModel> conflicts;

  /// Đã có công việc cùng tên và cùng giờ bắt đầu, không thêm lại.
  final bool alreadyAdded;

  static const titlePrefix = 'Tập luyện: ';

  String get title => '$titlePrefix$activity';

  bool get hasConflict => conflicts.isNotEmpty;
}

/// Đặt lịch tập của [HealthPlan] lên các ngày trong tuần tới và tìm xung đột
/// với công việc đã có.
///
/// Công việc chỉ có một mốc hạn chót, không có thời lượng. Vì vậy một việc được
/// coi là trùng khi hạn chót của nó nằm trong khoảng từ giờ bắt đầu đến giờ kết
/// thúc buổi tập.
class WorkoutScheduler {
  WorkoutScheduler._();

  static const _dayCount = 7;

  /// Sinh các buổi tập từ hôm nay trong [dayCount] ngày. Ngày nghỉ và giờ đã
  /// qua bị bỏ qua.
  static List<WorkoutSession> sessionsFor({
    required HealthPlan plan,
    required int sessionMinutes,
    required int startHour,
    required int startMinute,
    required List<TaskModel> tasks,
    DateTime? now,
    int dayCount = _dayCount,
  }) {
    final currentTime = now ?? DateTime.now();
    final open = tasks.where((task) => !task.isCompleted).toList();
    final sessions = <WorkoutSession>[];

    for (var offset = 0; offset < dayCount; offset++) {
      final day = DateTime(
        currentTime.year,
        currentTime.month,
        currentTime.day + offset,
      );
      // plan.days bắt đầu từ Thứ Hai, DateTime.weekday cũng từ 1 = Thứ Hai.
      final activity = plan.days[day.weekday - 1];
      if (activity.isRest) {
        continue;
      }

      final start = DateTime(
        day.year,
        day.month,
        day.day,
        startHour,
        startMinute,
      );
      if (start.isBefore(currentTime)) {
        continue;
      }
      final end = start.add(Duration(minutes: sessionMinutes));
      sessions.add(
        WorkoutSession(
          start: start,
          end: end,
          activity: activity.activity,
          conflicts: [
            for (final task in open)
              if (_inWindow(task.dueDate, start, end)) task,
          ],
          alreadyAdded: open.any(
            (task) =>
                task.title ==
                    '${WorkoutSession.titlePrefix}${activity.activity}' &&
                task.dueDate == start,
          ),
        ),
      );
    }
    return sessions;
  }

  static bool _inWindow(DateTime? due, DateTime start, DateTime end) {
    if (due == null) {
      return false;
    }
    return !due.isBefore(start) && !due.isAfter(end);
  }
}
