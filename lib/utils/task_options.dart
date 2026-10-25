import 'package:flutter/material.dart';

class TaskCategory {
  const TaskCategory({
    required this.id,
    required this.label,
    required this.color,
    required this.icon,
  });

  final String id;
  final String label;
  final Color color;
  final IconData icon;
}

const taskCategories = [
  TaskCategory(
    id: 'work',
    label: 'Công việc',
    color: Color(0xFF176B87),
    icon: Icons.work_outline_rounded,
  ),
  TaskCategory(
    id: 'personal',
    label: 'Cá nhân',
    color: Color(0xFF7B4B94),
    icon: Icons.person_outline_rounded,
  ),
  TaskCategory(
    id: 'study',
    label: 'Học tập',
    color: Color(0xFFB56B1F),
    icon: Icons.school_outlined,
  ),
  TaskCategory(
    id: 'health',
    label: 'Sức khỏe',
    color: Color(0xFF25855A),
    icon: Icons.favorite_border_rounded,
  ),
];

TaskCategory categoryFor(String id) {
  return taskCategories.firstWhere(
    (category) => category.id == id,
    orElse: () => taskCategories.first,
  );
}

enum TaskPriority { low, medium, high }

extension TaskPriorityDetails on TaskPriority {
  String get label => switch (this) {
    TaskPriority.low => 'Thấp',
    TaskPriority.medium => 'Vừa',
    TaskPriority.high => 'Cao',
  };

  Color get color => switch (this) {
    TaskPriority.low => const Color(0xFF607D8B),
    TaskPriority.medium => const Color(0xFFE08E0B),
    TaskPriority.high => const Color(0xFFC64B3C),
  };
}

TaskPriority priorityFor(int level) {
  if (level <= TaskPriority.low.index) {
    return TaskPriority.low;
  }
  if (level >= TaskPriority.high.index) {
    return TaskPriority.high;
  }
  return TaskPriority.medium;
}

enum TaskRecurrence { none, daily, weekly, monthly }

extension TaskRecurrenceDetails on TaskRecurrence {
  String get label => switch (this) {
    TaskRecurrence.none => 'Không lặp',
    TaskRecurrence.daily => 'Hàng ngày',
    TaskRecurrence.weekly => 'Hàng tuần',
    TaskRecurrence.monthly => 'Hàng tháng',
  };
}

TaskRecurrence recurrenceFor(int value) {
  if (value < 0 || value >= TaskRecurrence.values.length) {
    return TaskRecurrence.none;
  }
  return TaskRecurrence.values[value];
}

/// Tính hạn chót kế tiếp của công việc lặp lại. Nếu truyền [after], các lần
/// lặp đã trôi qua sẽ bị bỏ qua để công việc mới không bị quá hạn ngay.
DateTime? nextOccurrence(
  DateTime? dueDate,
  TaskRecurrence recurrence, {
  DateTime? after,
}) {
  if (dueDate == null || recurrence == TaskRecurrence.none) {
    return null;
  }

  var next = _advance(dueDate, recurrence, 1);
  if (after != null) {
    var steps = 1;
    while (!next.isAfter(after)) {
      steps++;
      next = _advance(dueDate, recurrence, steps);
    }
  }
  return next;
}

DateTime _advance(DateTime dueDate, TaskRecurrence recurrence, int steps) {
  return switch (recurrence) {
    TaskRecurrence.none => dueDate,
    TaskRecurrence.daily => DateTime(
      dueDate.year,
      dueDate.month,
      dueDate.day + steps,
      dueDate.hour,
      dueDate.minute,
    ),
    TaskRecurrence.weekly => DateTime(
      dueDate.year,
      dueDate.month,
      dueDate.day + 7 * steps,
      dueDate.hour,
      dueDate.minute,
    ),
    TaskRecurrence.monthly => _addMonths(dueDate, steps),
  };
}

// Giữ ngày gốc nhưng không vượt quá ngày cuối tháng (31/1 -> 28/2 -> 31/3).
DateTime _addMonths(DateTime date, int months) {
  final lastDay = DateTime(date.year, date.month + months + 1, 0).day;
  return DateTime(
    date.year,
    date.month + months,
    date.day < lastDay ? date.day : lastDay,
    date.hour,
    date.minute,
  );
}
