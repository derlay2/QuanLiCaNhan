import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../utils/task_options.dart';
import 'suggestion.dart';

/// Thực hiện hành động của một gợi ý khi người dùng bấm "Áp dụng".
Future<void> applySuggestionAction(SuggestionAction action) async {
  switch (action) {
    case SetBudgetAction(:final amount):
      await SettingsService.setMonthlyBudget(amount);
      ExpenseDb.notifyExternalChange();
    case AddExpenseAction():
      await ExpenseDb.add(
        amount: action.amount,
        isIncome: action.isIncome,
        categoryId: action.categoryId,
        date: DateTime.now(),
        note: action.note,
      );
    case AddBillTaskAction(:final title, :final dueDate):
      await LocalDb.createTask(
        title: title,
        dueDate: dueDate,
        categoryId: 'personal',
        recurrenceType: TaskRecurrence.monthly.index,
      );
      LocalDb.notifyExternalChange();
    case SetRecurrenceAction(:final taskId, :final recurrence):
      await LocalDb.updateTask(id: taskId, recurrenceType: recurrence);
      LocalDb.notifyExternalChange();
    case SetReminderAction(:final minutes):
      await SettingsService.setReminderMinutes(minutes);
      await NotificationService.cancelAll();
      await NotificationService.syncTasks(LocalDb.getTasksSnapshot());
      LocalDb.notifyExternalChange();
    case RaisePriorityAction(:final taskIds):
      for (final id in taskIds) {
        await LocalDb.updateTask(id: id, priorityLevel: 2);
      }
      LocalDb.notifyExternalChange();
  }
}
