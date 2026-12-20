import '../models/task_model.dart';
import '../utils/task_options.dart';
import 'task_advisor.dart';

/// Kế hoạch đầu ngày: việc tồn từ trước, việc vừa sức, và cảnh báo quá tải.
class MorningPlan {
  const MorningPlan({
    required this.carryOver,
    required this.chosen,
    required this.deferred,
    required this.plannedMinutes,
    required this.capacityMinutes,
  });

  /// Việc chưa xong từ các ngày trước, chuyển sang hôm nay.
  final List<TaskModel> carryOver;

  /// Việc được chọn để làm hôm nay, vừa trong sức chứa.
  final List<TaskModel> chosen;

  /// Việc để sang ngày sau vì vượt sức chứa.
  final List<TaskModel> deferred;

  /// Tổng thời lượng ước tính của mọi việc hôm nay và việc tồn.
  final int plannedMinutes;

  /// Sức chứa một ngày làm việc (phút).
  final int capacityMinutes;

  bool get overloaded => plannedMinutes > capacityMinutes;
}

/// Tổng kết cuối ngày, dùng câu hỏi nhẹ và thông điệp không gây áp lực.
class EveningSummary {
  const EveningSummary({
    required this.doneToday,
    required this.leftToday,
    required this.message,
  });

  final int doneToday;
  final int leftToday;
  final String message;
}

/// Khoảng nghỉ gợi ý: nghỉ trưa, nghỉ giữa ca dài, hoặc đệm giữa hai việc sát nhau.
class BreakSuggestion {
  const BreakSuggestion({
    required this.start,
    required this.end,
    required this.kind,
    required this.reason,
  });

  final DateTime start;
  final DateTime end;
  final BreakKind kind;
  final String reason;
}

enum BreakKind { lunch, rest, buffer }

class DayPlanner {
  DayPlanner._();

  /// Thời lượng mặc định khi việc không có giờ kết thúc.
  static const defaultTaskMinutes = 30;

  /// Thời lượng tối đa tính cho một việc, tránh việc kéo dài cả ngày làm sai tổng.
  static const maxTaskMinutes = 480;

  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Thời lượng ước tính của một việc, theo giờ bắt đầu và kết thúc.
  static int taskMinutes(TaskModel task) {
    final start = task.dueDate;
    final end = task.endAt;
    if (start == null || end == null || !end.isAfter(start)) {
      return defaultTaskMinutes;
    }
    final minutes = end.difference(start).inMinutes;
    return minutes.clamp(1, maxTaskMinutes);
  }

  /// Kế hoạch sáng. Chỉ xét việc chưa xong có hạn trong hôm nay hoặc trước đó.
  static MorningPlan morning(
    List<TaskModel> tasks,
    DateTime now, {
    int capacityMinutes = 360,
  }) {
    final today = dayOf(now);
    final candidates = TaskAdvisor.rank(tasks).where((task) {
      final due = task.dueDate;
      return due != null && !dayOf(due).isAfter(today);
    }).toList();

    final carryOver = candidates
        .where((task) => dayOf(task.dueDate!).isBefore(today))
        .toList();

    // Việc tồn được ưu tiên đưa lên trước, rồi mới đến việc của hôm nay.
    final ordered = [
      ...carryOver,
      ...candidates.where((task) => !carryOver.contains(task)),
    ];

    final chosen = <TaskModel>[];
    final deferred = <TaskModel>[];
    var used = 0;
    for (final task in ordered) {
      final minutes = taskMinutes(task);
      if (used + minutes <= capacityMinutes) {
        chosen.add(task);
        used += minutes;
      } else {
        deferred.add(task);
      }
    }

    final planned = ordered.fold<int>(0, (sum, t) => sum + taskMinutes(t));
    return MorningPlan(
      carryOver: carryOver,
      chosen: chosen,
      deferred: deferred,
      plannedMinutes: planned,
      capacityMinutes: capacityMinutes,
    );
  }

  /// Tổng kết buổi tối và câu nói nhẹ nhàng để khép ngày.
  static EveningSummary evening(List<TaskModel> tasks, DateTime now) {
    final today = dayOf(now);
    final done = tasks
        .where(
          (t) =>
              t.isCompleted &&
              t.completedAt != null &&
              dayOf(t.completedAt!) == today,
        )
        .length;
    final left = tasks
        .where(
          (t) =>
              !t.isCompleted && t.dueDate != null && dayOf(t.dueDate!) == today,
        )
        .length;

    final message = left == 0
        ? 'Hôm nay bạn đã hoàn thành các việc đã đặt. Nghỉ ngơi trọn vẹn nhé.'
        : 'Còn $left việc chưa xong. Chúng sẽ được xếp lại vào sáng mai, '
              'bạn không cần áy náy tối nay.';
    return EveningSummary(doneToday: done, leftToday: left, message: message);
  }

  /// Khóa lưu trạng thái "đã khép ngày" cho một ngày cụ thể.
  static String closedKey(DateTime now) {
    final d = dayOf(now);
    return 'day_closed_${d.year}-${_two(d.month)}-${_two(d.day)}';
  }

  /// Gợi ý nghỉ trưa, nghỉ giữa ca dài và đệm giữa các việc sát nhau trong ngày.
  static List<BreakSuggestion> breaks(
    List<TaskModel> tasks,
    DateTime day, {
    int bufferMinutes = 10,
    int maxContinuousMinutes = 180,
    int restMinutes = 15,
    int lunchStartHour = 12,
    int lunchMinutes = 60,
  }) {
    final date = dayOf(day);
    final busy = <_Span>[];
    for (final task in tasks) {
      final start = task.dueDate;
      if (task.isCompleted || start == null || dayOf(start) != date) {
        continue;
      }
      final end = task.endAt != null && task.endAt!.isAfter(start)
          ? task.endAt!
          : start.add(const Duration(minutes: defaultTaskMinutes));
      busy.add(_Span(start, end));
    }
    if (busy.isEmpty) {
      return const [];
    }
    busy.sort((a, b) => a.start.compareTo(b.start));

    final result = <BreakSuggestion>[];
    final lunchStart = DateTime(
      date.year,
      date.month,
      date.day,
      lunchStartHour,
    );
    final lunchEnd = lunchStart.add(Duration(minutes: lunchMinutes));
    final lunchFree = busy.every(
      (s) => !s.end.isAfter(lunchStart) || !s.start.isBefore(lunchEnd),
    );
    if (lunchFree) {
      result.add(
        BreakSuggestion(
          start: lunchStart,
          end: lunchEnd,
          kind: BreakKind.lunch,
          reason: 'Giữ giờ nghỉ trưa, hiện không có việc nào trùng.',
        ),
      );
    }

    // Đệm: hai việc liên tiếp cách nhau dưới [bufferMinutes] phút.
    var runningEnd = busy.first.end;
    for (var i = 1; i < busy.length; i++) {
      final next = busy[i];
      final gap = next.start.difference(runningEnd).inMinutes;
      if (gap >= 0 && gap < bufferMinutes) {
        result.add(
          BreakSuggestion(
            start: runningEnd,
            end: runningEnd.add(Duration(minutes: bufferMinutes)),
            kind: BreakKind.buffer,
            reason:
                'Hai việc cách nhau $gap phút, nên dời một việc để có $bufferMinutes phút đệm.',
          ),
        );
      }
      if (next.end.isAfter(runningEnd)) {
        runningEnd = next.end;
      }
    }

    // Nghỉ giữa ca: khối bận liên tục (khoảng trống dưới đệm coi như liền nhau).
    final runs = <_Span>[];
    for (final span in busy) {
      if (runs.isNotEmpty &&
          span.start.difference(runs.last.end).inMinutes < bufferMinutes) {
        if (span.end.isAfter(runs.last.end)) {
          runs.last.end = span.end;
        }
      } else {
        runs.add(_Span(span.start, span.end));
      }
    }
    for (final run in runs) {
      if (run.minutes >= maxContinuousMinutes) {
        final restStart = run.start.add(
          Duration(minutes: maxContinuousMinutes),
        );
        result.add(
          BreakSuggestion(
            start: restStart,
            end: restStart.add(Duration(minutes: restMinutes)),
            kind: BreakKind.rest,
            reason:
                'Đã làm liên tục ${maxContinuousMinutes ~/ 60} giờ, nên nghỉ $restMinutes phút.',
          ),
        );
      }
    }

    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }

  /// Việc có thể xử lý gọn trong [minutes] phút rảnh (đợi xe, đợi bạn).
  /// Việc có khoảng thời gian thì so với khoảng đó. Việc không có khoảng thì chỉ
  /// coi là nhỏ khi mức ưu tiên là Thấp, vì không đoán được độ dài của nó.
  static bool fitsFreeTime(TaskModel task, int minutes) {
    if (task.isCompleted) {
      return false;
    }
    final start = task.dueDate;
    final end = task.endAt;
    if (start != null && end != null && end.isAfter(start)) {
      return end.difference(start).inMinutes <= minutes;
    }
    return task.priorityLevel <= TaskPriority.low.index;
  }

  /// Danh sách việc nhỏ cho khoảng rảnh [minutes], xếp theo thứ tự ưu tiên.
  static List<TaskModel> quickTasks(
    List<TaskModel> tasks, {
    required int minutes,
  }) {
    return TaskAdvisor.rank(
      tasks,
    ).where((task) => fitsFreeTime(task, minutes)).toList();
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}

class _Span {
  _Span(this.start, this.end);

  final DateTime start;
  DateTime end;

  int get minutes => end.difference(start).inMinutes;
}
