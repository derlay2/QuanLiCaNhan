import 'package:flutter/material.dart';

enum SuggestionType {
  budgetForecast,
  setBudget,
  categorySpike,
  recurringExpense,
  billReminder,
  recurringTask,
  reminderLead,
  lateCategory,
  timeConflict,
  lateRisk,
}

/// Hành động được thực hiện khi người dùng bấm "Áp dụng".
sealed class SuggestionAction {
  const SuggestionAction();
}

class SetBudgetAction extends SuggestionAction {
  const SetBudgetAction(this.amount);
  final int amount;
}

class AddExpenseAction extends SuggestionAction {
  const AddExpenseAction({
    required this.amount,
    required this.categoryId,
    required this.note,
    required this.isIncome,
  });

  final int amount;
  final String categoryId;
  final String note;
  final bool isIncome;
}

/// Tạo việc nhắc trả một khoản, lặp hằng tháng.
class AddBillTaskAction extends SuggestionAction {
  const AddBillTaskAction({required this.title, required this.dueDate});
  final String title;
  final DateTime dueDate;
}

class SetRecurrenceAction extends SuggestionAction {
  const SetRecurrenceAction({required this.taskId, required this.recurrence});
  final String taskId;
  final int recurrence;
}

class SetReminderAction extends SuggestionAction {
  const SetReminderAction(this.minutes);
  final int minutes;
}

class RaisePriorityAction extends SuggestionAction {
  const RaisePriorityAction(this.taskIds);
  final List<String> taskIds;
}

class Suggestion {
  const Suggestion({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.icon,
    required this.color,
    required this.weight,
    this.action,
    this.actionLabel,
  });

  /// Khóa ổn định, gồm cả kỳ áp dụng (tháng/tuần) để gợi ý đã bỏ qua không
  /// hiện lại trong cùng kỳ.
  final String id;
  final SuggestionType type;
  final String title;
  final String message;
  final IconData icon;
  final Color color;

  /// Mức quan trọng 0..1, dùng để sắp xếp.
  final double weight;
  final SuggestionAction? action;
  final String? actionLabel;
}
