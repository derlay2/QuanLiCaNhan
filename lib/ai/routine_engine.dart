import '../models/task_model.dart';
import '../utils/task_options.dart';
import 'personal_memory.dart';

/// Chu kỳ của một thói quen có khung giờ cố định.
enum RoutineCadence { daily, weekly, monthly }

/// Thói quen học được: cùng tên việc, cùng khung giờ, lặp theo ngày/tuần/tháng.
class Routine {
  const Routine({
    required this.title,
    required this.cadence,
    required this.startMinute,
    required this.endMinute,
    required this.occurrences,
    this.weekday,
    this.dayOfMonth,
  });

  final String title;
  final RoutineCadence cadence;
  final int startMinute;
  final int endMinute;
  final int occurrences;

  /// Thứ trong tuần (DateTime.monday..sunday) với thói quen hằng tuần.
  final int? weekday;

  /// Ngày trong tháng với thói quen hằng tháng.
  final int? dayOfMonth;

  String get timeLabel =>
      '${formatClock(startMinute)}–${formatClock(endMinute)}';

  String get cadenceLabel => switch (cadence) {
    RoutineCadence.daily => 'hằng ngày',
    RoutineCadence.weekly => 'hằng tuần',
    RoutineCadence.monthly => 'hằng tháng',
  };

  /// Thói quen này có áp dụng vào [day] không.
  bool appliesOn(DateTime day) => switch (cadence) {
    RoutineCadence.daily => true,
    RoutineCadence.weekly => day.weekday == weekday,
    RoutineCadence.monthly => day.day == dayOfMonth,
  };
}

/// Hai việc trùng giờ trong cùng một ngày, kèm lời khuyên nên bỏ việc nào.
class TimeConflict {
  const TimeConflict({
    required this.first,
    required this.second,
    required this.overlapStart,
    required this.overlapEnd,
    required this.drop,
    required this.keep,
    required this.reason,
  });

  final TaskModel first;
  final TaskModel second;
  final DateTime overlapStart;
  final DateTime overlapEnd;

  /// Việc nên bỏ hoặc dời.
  final TaskModel drop;

  /// Việc nên giữ.
  final TaskModel keep;

  /// Lý do chọn việc giữ, để hiển thị trong lời khuyên.
  final String reason;

  String get advice {
    final overlap =
        '${formatClock(overlapStart.hour * 60 + overlapStart.minute)}–'
        '${formatClock(overlapEnd.hour * 60 + overlapEnd.minute)}';
    return '“${drop.title}” (${_window(drop)}) trùng “${keep.title}” '
        '(${_window(keep)}) lúc $overlap. Nên bỏ hoặc dời “${drop.title}”, '
        'vì $reason.';
  }

  static String _window(TaskModel task) {
    final start = task.dueDate!;
    final end = task.endAt!;
    return '${formatClock(start.hour * 60 + start.minute)}–'
        '${formatClock(end.hour * 60 + end.minute)}';
  }
}

/// `7h`, `7h30`: cách viết giờ ngắn gọn dùng trong app.
String formatClock(int minutes) {
  final hour = minutes ~/ 60;
  final minute = minutes % 60;
  return minute == 0
      ? '${hour}h'
      : '${hour}h${minute.toString().padLeft(2, '0')}';
}

/// Học thói quen từ các việc có khung giờ (dueDate là giờ bắt đầu, endAt là giờ
/// kết thúc) và tìm việc trùng giờ. Chỉ dùng thống kê đơn giản, không gọi mạng.
class RoutineEngine {
  RoutineEngine._();

  /// Sai số cho phép khi so giờ bắt đầu và kết thúc (phút).
  static const toleranceMinutes = 30;

  /// Số ngày nhìn lại tối đa khi học thói quen.
  static const lookbackDays = 120;

  /// Thói quen cần có ít nhất số ngày khác nhau này mới được tính.
  static const minOccurrences = 3;

  static String normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _minutesOf(DateTime d) => d.hour * 60 + d.minute;

  static bool _hasWindow(TaskModel t) =>
      t.dueDate != null &&
      t.endAt != null &&
      t.endAt!.isAfter(t.dueDate!) &&
      _dayOf(t.dueDate!) == _dayOf(t.endAt!);

  /// Học các thói quen từ [tasks], tính đến [now].
  static List<Routine> learn(List<TaskModel> tasks, DateTime now) {
    final since = _dayOf(now).subtract(const Duration(days: lookbackDays));
    final byTitle = <String, List<_Occurrence>>{};
    for (final task in tasks) {
      if (!_hasWindow(task) || task.dueDate!.isBefore(since)) {
        continue;
      }
      final key = normalize(task.title);
      if (key.isEmpty) {
        continue;
      }
      final forgotten = PersonalMemory.forgottenAt(
        PersonalMemory.routineTopic(key),
      );
      if (forgotten != null && !task.createdAt.isAfter(forgotten)) {
        continue;
      }
      byTitle
          .putIfAbsent(key, () => [])
          .add(
            _Occurrence(
              title: task.title,
              day: _dayOf(task.dueDate!),
              start: _minutesOf(task.dueDate!),
              end: _minutesOf(task.endAt!),
            ),
          );
    }

    final routines = <Routine>[];
    for (final occurrences in byTitle.values) {
      for (final cluster in _clusterBySlot(occurrences)) {
        final routine = _classify(cluster, now);
        if (routine != null) {
          routines.add(routine);
        }
      }
    }
    routines.sort((a, b) => b.occurrences.compareTo(a.occurrences));
    return routines;
  }

  /// Gom các lần xuất hiện có giờ gần nhau thành một khung giờ.
  static List<List<_Occurrence>> _clusterBySlot(List<_Occurrence> items) {
    final clusters = <List<_Occurrence>>[];
    for (final item in items) {
      final match = clusters.where((c) {
        final anchor = c.first;
        return (anchor.start - item.start).abs() <= toleranceMinutes &&
            (anchor.end - item.end).abs() <= toleranceMinutes;
      }).firstOrNull;
      if (match == null) {
        clusters.add([item]);
      } else {
        match.add(item);
      }
    }
    return clusters;
  }

  static Routine? _classify(List<_Occurrence> cluster, DateTime now) {
    final days = {for (final o in cluster) o.day};
    if (days.length < minOccurrences) {
      return null;
    }
    final latest = cluster.reduce((a, b) => a.day.isAfter(b.day) ? a : b);
    if (now.difference(latest.day).inDays > 60) {
      return null; // Đã ngừng lâu rồi, không còn là thói quen hiện tại.
    }
    final weekdays = {for (final d in days) d.weekday};
    final monthsWithDay = {for (final d in days) '${d.year}-${d.month}'};
    final daysOfMonth = {for (final d in days) d.day};

    RoutineCadence? cadence;
    int? weekday;
    int? dayOfMonth;
    if (weekdays.length >= 5) {
      cadence = RoutineCadence.daily;
    } else if (weekdays.length == 1) {
      cadence = RoutineCadence.weekly;
      weekday = weekdays.first;
    } else if (daysOfMonth.length == 1 &&
        monthsWithDay.length >= minOccurrences) {
      cadence = RoutineCadence.monthly;
      dayOfMonth = daysOfMonth.first;
    }
    if (cadence == null) {
      return null;
    }
    return Routine(
      title: latest.title,
      cadence: cadence,
      startMinute: _median([for (final o in cluster) o.start]),
      endMinute: _median([for (final o in cluster) o.end]),
      occurrences: days.length,
      weekday: weekday,
      dayOfMonth: dayOfMonth,
    );
  }

  static int _median(List<int> values) {
    final sorted = [...values]..sort();
    return sorted[sorted.length ~/ 2];
  }

  /// Các cặp việc chưa xong, có giờ, trùng nhau trong [days] ngày tới.
  static List<TimeConflict> conflicts(
    List<TaskModel> tasks,
    DateTime now, {
    int days = 14,
    List<Routine> routines = const [],
  }) {
    final today = _dayOf(now);
    final horizon = today.add(Duration(days: days));
    final open =
        tasks
            .where(
              (t) =>
                  !t.isCompleted &&
                  _hasWindow(t) &&
                  !_dayOf(t.dueDate!).isBefore(today) &&
                  _dayOf(t.dueDate!).isBefore(horizon),
            )
            .toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final routineTitles = {for (final r in routines) normalize(r.title)};

    final result = <TimeConflict>[];
    for (var i = 0; i < open.length; i++) {
      for (var j = i + 1; j < open.length; j++) {
        final a = open[i];
        final b = open[j];
        // Sắp theo giờ bắt đầu: các việc sau b chỉ bắt đầu muộn hơn hoặc ở ngày sau,
        // nên khi b sang ngày khác hoặc bắt đầu sau khi a kết thúc thì dừng vòng trong.
        if (_dayOf(a.dueDate!) != _dayOf(b.dueDate!)) {
          break;
        }
        // Trùng khi b bắt đầu trước khi a kết thúc.
        if (!b.dueDate!.isBefore(a.endAt!)) {
          break;
        }
        final overlapStart = b.dueDate!;
        final overlapEnd = a.endAt!.isBefore(b.endAt!) ? a.endAt! : b.endAt!;
        final keep = _pickKeep(a, b, routineTitles);
        final drop = identical(keep, a) ? b : a;
        result.add(
          TimeConflict(
            first: a,
            second: b,
            overlapStart: overlapStart,
            overlapEnd: overlapEnd,
            drop: drop,
            keep: keep,
            reason: _reasonFor(keep, drop, routineTitles),
          ),
        );
      }
    }
    return result;
  }

  /// Việc nào nên giữ: thói quen đều đặn trước, rồi ưu tiên cao hơn, rồi bắt đầu sớm hơn.
  static TaskModel _pickKeep(
    TaskModel a,
    TaskModel b,
    Set<String> routineTitles,
  ) {
    final routineA = routineTitles.contains(normalize(a.title));
    final routineB = routineTitles.contains(normalize(b.title));
    if (routineA != routineB) {
      return routineA ? a : b;
    }
    if (a.priorityLevel != b.priorityLevel) {
      return a.priorityLevel > b.priorityLevel ? a : b;
    }
    return a.dueDate!.isAfter(b.dueDate!) ? b : a;
  }

  static String _reasonFor(
    TaskModel keep,
    TaskModel drop,
    Set<String> routineTitles,
  ) {
    if (routineTitles.contains(normalize(keep.title)) &&
        !routineTitles.contains(normalize(drop.title))) {
      return 'đây là thói quen đều đặn của bạn';
    }
    if (keep.priorityLevel != drop.priorityLevel) {
      return 'mức ưu tiên ${priorityFor(keep.priorityLevel).label.toLowerCase()} '
          'cao hơn';
    }
    return 'việc này bắt đầu sớm hơn';
  }

  /// Các việc chưa xong trùng với khung giờ [start]–[end] trong cùng ngày.
  static List<TaskModel> overlapping(
    DateTime start,
    DateTime end,
    List<TaskModel> tasks,
  ) {
    return [
      for (final t in tasks)
        if (!t.isCompleted &&
            _hasWindow(t) &&
            _dayOf(t.dueDate!) == _dayOf(start) &&
            start.isBefore(t.endAt!) &&
            t.dueDate!.isBefore(end))
          t,
    ];
  }

  /// Thói quen áp dụng cho [day] có cùng tên [title] (không phân biệt hoa thường).
  static Routine? routineFor(
    String title,
    DateTime day,
    List<Routine> routines,
  ) {
    final key = normalize(title);
    return routines
        .where((r) => normalize(r.title) == key && r.appliesOn(day))
        .firstOrNull;
  }
}

class _Occurrence {
  const _Occurrence({
    required this.title,
    required this.day,
    required this.start,
    required this.end,
  });

  final String title;
  final DateTime day;
  final int start;
  final int end;
}
