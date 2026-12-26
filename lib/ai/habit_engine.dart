import 'package:flutter/material.dart';

import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/task_options.dart';
import '../utils/vietnamese_text.dart';
import 'late_risk.dart';
import 'routine_engine.dart';
import 'spending_forecast.dart';
import 'suggestion.dart';
import 'task_money.dart';

/// Dữ liệu đầu vào cho [HabitEngine].
class HabitInput {
  const HabitInput({
    required this.now,
    this.tasks = const [],
    this.expenses = const [],
    this.monthlyBudget = 0,
    this.reminderMinutes = 1440,
  });

  final DateTime now;
  final List<TaskModel> tasks;
  final List<ExpenseModel> expenses;
  final int monthlyBudget;
  final int reminderMinutes;
}

/// Các lựa chọn "nhắc trước hạn" có trong Cài đặt, tăng dần.
const reminderLeadOptions = [0, 15, 30, 60, 180, 1440, 2880];

String reminderLeadLabel(int minutes) {
  if (minutes == 0) {
    return 'đúng hạn';
  }
  if (minutes % 1440 == 0) {
    return 'trước ${minutes ~/ 1440} ngày';
  }
  if (minutes % 60 == 0) {
    return 'trước ${minutes ~/ 60} giờ';
  }
  return 'trước $minutes phút';
}

/// Phân tích thói quen từ dữ liệu trên máy và đưa ra gợi ý. Chỉ dùng thống kê
/// đơn giản, có ngưỡng số mẫu tối thiểu để tránh gợi ý sai khi còn ít dữ liệu.
class HabitEngine {
  HabitEngine._();

  static List<Suggestion> taskSuggestions(HabitInput input) => [
    ..._lateRisks(input),
    ?_reminderLead(input),
    ..._lateCategories(input),
    ..._recurringTasks(input),
    ..._timeConflicts(input),
  ];

  static List<Suggestion> financeSuggestions(HabitInput input) => [
    ?_budgetForecast(input),
    ?_setBudget(input),
    ?_categorySpike(input),
    ..._recurringExpenses(input),
    ..._billReminders(input),
  ];

  // --- Chi tiêu --------------------------------------------------------------

  static String _monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  static int _monthIndex(DateTime d) => d.year * 12 + d.month - 1;

  static Iterable<ExpenseModel> _spending(HabitInput input) =>
      input.expenses.where((e) => !e.isIncome);

  static Suggestion? _budgetForecast(HabitInput input) {
    final budget = input.monthlyBudget;
    final now = input.now;
    if (budget <= 0 || now.day < 5) {
      return null;
    }
    final spent = _spending(input)
        .where((e) => e.date.year == now.year && e.date.month == now.month)
        .fold(0, (sum, e) => sum + e.amount);
    if (spent >= budget) {
      return null; // Đã vượt: màn hình chi tiêu đã báo rõ.
    }
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final forecast = SpendingForecast.of(input.expenses, now);
    final projected = forecast.total;
    if (projected <= budget * 1.05) {
      return null;
    }
    final remainingDays = daysInMonth - now.day + 1;
    final allowedPerDay = ((budget - spent) / remainingDays).floor();
    return Suggestion(
      id: 'budget_forecast:${_monthKey(now)}',
      type: SuggestionType.budgetForecast,
      title: 'Có thể vượt ngân sách tháng này',
      message:
          'Bạn đang chi khoảng ${formatMoneyShort(forecast.perDay)}/ngày'
          '${forecast.upcomingFixed == 0 ? '' : ', và còn khoảng ${formatMoneyShort(forecast.upcomingFixed)} khoản cố định chưa trả'}. '
          'Dự báo cuối tháng sẽ chi ${formatMoneyShort(projected)}, '
          'vượt ${formatMoneyShort(projected - budget)}. Để giữ ngân sách, '
          'mỗi ngày còn lại nên chi tối đa ${formatMoneyShort(allowedPerDay)}.',
      icon: Icons.trending_up_rounded,
      color: const Color(0xFFC64B3C),
      weight: 0.9,
    );
  }

  static Suggestion? _setBudget(HabitInput input) {
    if (input.monthlyBudget > 0) {
      return null;
    }
    final current = _monthIndex(input.now);
    final totals = <int, int>{};
    for (final e in _spending(input)) {
      final month = _monthIndex(e.date);
      if (month < current && month >= current - 3) {
        totals.update(month, (v) => v + e.amount, ifAbsent: () => e.amount);
      }
    }
    if (totals.length < 2) {
      return null;
    }
    final average = totals.values.reduce((a, b) => a + b) / totals.length;
    // Làm tròn lên 100k cho dễ nhớ.
    final suggested = ((average / 100000).ceil() * 100000).toInt();
    return Suggestion(
      id: 'set_budget:${_monthKey(input.now)}',
      type: SuggestionType.setBudget,
      title: 'Đặt ngân sách tháng?',
      message:
          'Trung bình ${totals.length} tháng gần đây bạn chi '
          '${formatMoneyShort(average.round())}/tháng. Đặt ngân sách '
          '${formatMoneyShort(suggested)} để app cảnh báo khi sắp vượt?',
      icon: Icons.savings_rounded,
      color: const Color(0xFF176B87),
      weight: 0.5,
      action: SetBudgetAction(suggested),
      actionLabel: 'Đặt ${formatMoneyShort(suggested)}',
    );
  }

  static DateTime _weekStart(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

  static Suggestion? _categorySpike(HabitInput input) {
    final thisWeek = _weekStart(input.now);
    final current = <String, int>{};
    final previous = <String, int>{};
    final weeksWithData = <DateTime>{};
    for (final e in _spending(input)) {
      final week = _weekStart(e.date);
      if (week == thisWeek) {
        current.update(
          e.categoryId,
          (v) => v + e.amount,
          ifAbsent: () => e.amount,
        );
      } else if (week.isBefore(thisWeek) &&
          !week.isBefore(
            DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 28),
          )) {
        weeksWithData.add(week);
        previous.update(
          e.categoryId,
          (v) => v + e.amount,
          ifAbsent: () => e.amount,
        );
      }
    }
    if (weeksWithData.length < 3) {
      return null;
    }

    MapEntry<String, int>? best;
    var bestRatio = 0.0;
    for (final entry in current.entries) {
      final average = (previous[entry.key] ?? 0) / weeksWithData.length;
      if (average <= 0) {
        continue;
      }
      final ratio = entry.value / average;
      if (ratio >= 1.4 &&
          entry.value - average >= 100000 &&
          ratio > bestRatio) {
        best = entry;
        bestRatio = ratio;
      }
    }
    if (best == null) {
      return null;
    }
    final category = expenseCategoryFor(best.key);
    final average = ((previous[best.key] ?? 0) / weeksWithData.length).round();
    return Suggestion(
      id: 'spike:${best.key}:${_monthKey(thisWeek)}-${thisWeek.day}',
      type: SuggestionType.categorySpike,
      title: '${category.label} tuần này tăng mạnh',
      message:
          'Tuần này bạn đã chi ${formatMoneyShort(best.value)} cho '
          '${category.label.toLowerCase()}, gấp '
          '${bestRatio.toStringAsFixed(1).replaceAll('.', ',')} lần mức '
          'trung bình ${formatMoneyShort(average)}/tuần.',
      icon: category.icon,
      color: category.color,
      weight: 0.6,
    );
  }

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static List<Suggestion> _recurringExpenses(HabitInput input) {
    final now = input.now;
    final current = _monthIndex(now);
    final groups = <String, List<ExpenseModel>>{};
    for (final e in input.expenses) {
      final note = _normalize(e.note);
      if (note.isNotEmpty) {
        groups.putIfAbsent('${e.isIncome}|$note', () => []).add(e);
      }
    }

    final result = <Suggestion>[];
    for (final items in groups.values) {
      final months = items.map((e) => _monthIndex(e.date)).toSet();
      final recentMonths = months
          .where((m) => m < current && m >= current - 4)
          .length;
      if (recentMonths < 3 ||
          !months.contains(current - 1) ||
          months.contains(current)) {
        continue;
      }
      final days = items.map((e) => e.date.day).toList()..sort();
      final typicalDay = days[days.length ~/ 2];
      if (now.day < typicalDay - 1) {
        continue;
      }
      final amounts = items.map((e) => e.amount).toList()..sort();
      final amount = amounts[amounts.length ~/ 2];
      final latest = items.reduce((a, b) => a.date.isAfter(b.date) ? a : b);
      result.add(
        Suggestion(
          id: 'recur_exp:${_normalize(latest.note)}:${_monthKey(now)}',
          type: SuggestionType.recurringExpense,
          title: 'Khoản định kỳ: ${latest.note}',
          message:
              'Tháng nào bạn cũng ${latest.isIncome ? 'nhận' : 'chi'} khoản '
              'này (khoảng ngày $typicalDay, ${formatMoneyShort(amount)}). '
              'Tháng này chưa ghi, ghi luôn nhé?',
          icon: Icons.event_repeat_rounded,
          color: expenseCategoryFor(latest.categoryId).color,
          weight: 0.7,
          action: AddExpenseAction(
            amount: amount,
            categoryId: latest.categoryId,
            note: latest.note,
            isIncome: latest.isIncome,
          ),
          actionLabel: 'Ghi ${formatMoneyShort(amount)}',
        ),
      );
    }
    return result;
  }

  static final _monthInNote = RegExp(
    r'\s*(?:tháng|thang|t)\s*\d{1,2}(?:/\d{2,4})?',
    caseSensitive: false,
  );
  static const _payVerbs = ['đóng', 'trả', 'nộp', 'mua', 'nạp', 'thanh toán'];

  /// "Tiền trọ tháng 11" -> "Đóng tiền trọ".
  static String _billTitle(String note) {
    final name = note.replaceAll(_monthInNote, '').trim();
    final words = VietnameseWords(name);
    if (_payVerbs.any((verb) => words.indexOf(verb) == 0)) {
      return name;
    }
    return words.indexOf('tiền') == 0
        ? 'Đóng ${name[0].toLowerCase()}${name.substring(1)}'
        : 'Trả $name';
  }

  /// Khoản tháng nào cũng trả một lần mà chưa có việc nhắc.
  static List<Suggestion> _billReminders(HabitInput input) {
    final now = input.now;
    final current = _monthIndex(now);
    final bills = <(Set<String>, List<ExpenseModel>)>[];
    for (final e in _spending(input)) {
      final topic = TaskMoney.topic(e.note);
      if (topic.isEmpty ||
          SpendingForecast.isEnded(e) ||
          _monthIndex(e.date) < current - 3 ||
          _monthIndex(e.date) > current) {
        continue;
      }
      final known = bills.where((b) => TaskMoney.sameTopic(b.$1, topic));
      if (known.isEmpty) {
        bills.add((topic, [e]));
      } else {
        known.first.$2.add(e);
      }
    }

    final result = <Suggestion>[];
    for (final (topic, items) in bills) {
      final perMonth = <int, int>{};
      for (final e in items) {
        perMonth.update(_monthIndex(e.date), (v) => v + 1, ifAbsent: () => 1);
      }
      final everyMonth = [
        1,
        2,
        3,
      ].every((back) => perMonth[current - back] == 1);
      final hasTask = input.tasks.any(
        (task) =>
            !task.isCompleted &&
            TaskMoney.sameTopic(TaskMoney.topic(task.title), topic),
      );
      if (!everyMonth || hasTask) {
        continue;
      }
      final days = items.map((e) => e.date.day).toList()..sort();
      final day = days[days.length ~/ 2];
      final paid = perMonth.containsKey(current);
      DateTime dueIn(int year, int month) {
        final last = DateTime(year, month + 1, 0).day;
        return DateTime(year, month, day > last ? last : day, 9);
      }

      final thisMonth = dueIn(now.year, now.month);
      final due = paid || !thisMonth.isAfter(now)
          ? dueIn(now.year, now.month + 1)
          : thisMonth;
      final latest = items.reduce((a, b) => a.date.isAfter(b.date) ? a : b);
      final title = _billTitle(latest.note);
      result.add(
        Suggestion(
          id: 'bill_task:${(topic.toList()..sort()).join(' ')}',
          type: SuggestionType.billReminder,
          title: 'Nhắc "$title" mỗi tháng?',
          message:
              'Ba tháng nay bạn đều trả khoản này khoảng ngày $day. App tạo '
              'việc lặp hằng tháng, bắt đầu ${due.day}/${due.month}. Làm xong '
              'thì app hỏi ghi khoản chi luôn.',
          icon: Icons.notification_add_rounded,
          color: expenseCategoryFor(latest.categoryId).color,
          weight: 0.65,
          action: AddBillTaskAction(title: title, dueDate: due),
          actionLabel: 'Tạo việc nhắc',
        ),
      );
    }
    return result;
  }

  // --- Công việc -------------------------------------------------------------

  /// Việc đã hoàn thành có hạn chót, mới nhất trước.
  static List<TaskModel> _completedWithDue(HabitInput input, {int? days}) {
    final since = days == null
        ? null
        : input.now.subtract(Duration(days: days));
    final items = input.tasks
        .where(
          (t) =>
              t.isCompleted &&
              t.completedAt != null &&
              t.dueDate != null &&
              (since == null || t.completedAt!.isAfter(since)),
        )
        .toList();
    items.sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    return items;
  }

  static bool _isLate(TaskModel t) => t.completedAt!.isAfter(t.dueDate!);

  static Suggestion? _reminderLead(HabitInput input) {
    final recent = _completedWithDue(input).take(30).toList();
    if (recent.length < 8) {
      return null;
    }
    final late = recent.where(_isLate).length;
    if (late / recent.length < 0.4) {
      return null;
    }
    final next = reminderLeadOptions
        .where((m) => m > input.reminderMinutes)
        .firstOrNull;
    if (next == null) {
      return null;
    }
    return Suggestion(
      id: 'reminder_lead:${input.reminderMinutes}',
      type: SuggestionType.reminderLead,
      title: 'Nhắc sớm hơn để kịp hạn?',
      message:
          '$late/${recent.length} việc gần đây bạn hoàn thành sau hạn chót. '
          'Đổi giờ nhắc từ ${reminderLeadLabel(input.reminderMinutes)} '
          'sang ${reminderLeadLabel(next)}?',
      icon: Icons.alarm_add_rounded,
      color: const Color(0xFFE08E0B),
      weight: 0.7,
      action: SetReminderAction(next),
      actionLabel: 'Nhắc ${reminderLeadLabel(next)}',
    );
  }

  /// Việc sắp tới hạn mà mô hình học từ lịch sử cho là dễ trễ nhất.
  static List<Suggestion> _lateRisks(HabitInput input) {
    final now = input.now;
    final model = LateRiskModel.train(input.tasks, now);
    if (model == null) {
      return const [];
    }
    final risky = <(TaskModel, LateRisk)>[
      for (final task in input.tasks)
        if (task.dueDate case final due?
            when due.isAfter(now) && due.difference(now).inDays < 7)
          if (model.riskOf(task) case final risk?
              when risk.probability >= LateRiskModel.warnFrom)
            (task, risk),
    ]..sort((a, b) => b.$2.probability.compareTo(a.$2.probability));
    return [
      for (final (task, risk) in risky.take(2))
        Suggestion(
          id: 'late_risk:${task.id}',
          type: SuggestionType.lateRisk,
          title: '"${task.title}" dễ bị trễ',
          message:
              'Khả năng trễ khoảng ${(risk.probability * 100).round()}%, học từ '
              'thói quen của bạn: ${risk.reason}. Nên bắt đầu sớm hơn.',
          icon: Icons.timelapse_rounded,
          color: const Color(0xFFC64B3C),
          weight: 0.85,
          action: task.priorityLevel < 2
              ? RaisePriorityAction([task.id])
              : null,
          actionLabel: task.priorityLevel < 2 ? 'Tăng ưu tiên' : null,
        ),
    ];
  }

  static List<Suggestion> _lateCategories(HabitInput input) {
    final recent = _completedWithDue(input, days: 60);
    final total = <String, int>{};
    final late = <String, int>{};
    for (final t in recent) {
      total.update(t.categoryId, (v) => v + 1, ifAbsent: () => 1);
      if (_isLate(t)) {
        late.update(t.categoryId, (v) => v + 1, ifAbsent: () => 1);
      }
    }

    final result = <Suggestion>[];
    for (final entry in total.entries) {
      final lateCount = late[entry.key] ?? 0;
      if (entry.value < 5 || lateCount / entry.value < 0.5) {
        continue;
      }
      final category = categoryFor(entry.key);
      final open = input.tasks
          .where(
            (t) =>
                !t.isCompleted &&
                t.categoryId == entry.key &&
                t.dueDate != null &&
                priorityFor(t.priorityLevel) != TaskPriority.high,
          )
          .map((t) => t.id)
          .toList();
      result.add(
        Suggestion(
          id: 'late_cat:${entry.key}:${_monthKey(input.now)}',
          type: SuggestionType.lateCategory,
          title: 'Việc ${category.label} hay bị trễ',
          message:
              '$lateCount/${entry.value} việc ${category.label.toLowerCase()} '
              'trong 2 tháng qua xong sau hạn chót.'
              '${open.isEmpty ? ' Thử đặt hạn sớm hơn cho các việc loại này.' : ' Nâng ${open.length} việc đang mở lên ưu tiên Cao?'}',
          icon: category.icon,
          color: category.color,
          weight: 0.5,
          action: open.isEmpty ? null : RaisePriorityAction(open),
          actionLabel: open.isEmpty ? null : 'Nâng ưu tiên',
        ),
      );
    }
    return result;
  }

  /// Việc trùng giờ trong 14 ngày tới, kèm lời khuyên nên bỏ việc nào.
  static List<Suggestion> _timeConflicts(HabitInput input) {
    final routines = RoutineEngine.learn(input.tasks, input.now);
    final conflicts = RoutineEngine.conflicts(
      input.tasks,
      input.now,
      routines: routines,
    );
    return [
      for (final conflict in conflicts.take(3))
        Suggestion(
          id: 'time_conflict:${conflict.drop.id}:${conflict.keep.id}',
          type: SuggestionType.timeConflict,
          title: 'Hai việc trùng giờ',
          message: conflict.advice,
          icon: Icons.event_busy_rounded,
          color: const Color(0xFFC64B3C),
          weight: 0.8,
        ),
    ];
  }

  static List<Suggestion> _recurringTasks(HabitInput input) {
    final groups = <String, List<TaskModel>>{};
    for (final t in input.tasks) {
      if (t.recurrenceType == TaskRecurrence.none.index) {
        groups.putIfAbsent(_normalize(t.title), () => []).add(t);
      }
    }

    final result = <Suggestion>[];
    for (final items in groups.values) {
      if (items.length < 3) {
        continue;
      }
      items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      final recent = items.sublist(items.length - 3);
      final gaps = [
        for (var i = 1; i < recent.length; i++)
          DateTime(
                recent[i].createdAt.year,
                recent[i].createdAt.month,
                recent[i].createdAt.day,
              )
              .difference(
                DateTime(
                  recent[i - 1].createdAt.year,
                  recent[i - 1].createdAt.month,
                  recent[i - 1].createdAt.day,
                ),
              )
              .inDays,
      ];
      final TaskRecurrence? pattern = gaps.every((g) => g == 1)
          ? TaskRecurrence.daily
          : gaps.every((g) => g >= 6 && g <= 8)
          ? TaskRecurrence.weekly
          : gaps.every((g) => g >= 27 && g <= 32)
          ? TaskRecurrence.monthly
          : null;
      if (pattern == null) {
        continue;
      }
      final target = items.reversed
          .where((t) => !t.isCompleted && t.dueDate != null)
          .firstOrNull;
      if (target == null) {
        continue;
      }
      result.add(
        Suggestion(
          id: 'recur_task:${_normalize(target.title)}',
          type: SuggestionType.recurringTask,
          title: 'Biến "${target.title}" thành việc lặp lại?',
          message:
              'Bạn đã tạo việc này ${items.length} lần, đều đặn '
              '${pattern.label.toLowerCase()}. Đặt lặp tự động để khỏi tạo '
              'lại mỗi lần.',
          icon: Icons.repeat_rounded,
          color: const Color(0xFF176B87),
          weight: 0.6,
          action: SetRecurrenceAction(
            taskId: target.id,
            recurrence: pattern.index,
          ),
          actionLabel: 'Lặp ${pattern.label.toLowerCase()}',
        ),
      );
    }
    return result;
  }
}
