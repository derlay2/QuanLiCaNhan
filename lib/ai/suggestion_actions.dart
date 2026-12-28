import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/undo.dart';
import '../utils/task_options.dart';
import 'suggestion.dart';

/// Thực hiện hành động của một gợi ý khi người dùng bấm "Áp dụng". Trả về cách
/// hoàn tác.
Future<Undo> applySuggestionAction(SuggestionAction action) async {
  switch (action) {
    case SetBudgetAction(:final amount):
      final before = SettingsService.monthlyBudget;
      await _setBudget(amount);
      return Undo(() => _setBudget(before));
    case AddExpenseAction():
      final added = await ExpenseDb.add(
        amount: action.amount,
        isIncome: action.isIncome,
        categoryId: action.categoryId,
        date: DateTime.now(),
        note: action.note,
      );
      return Undo.addedExpense(added.id);
    case AddBillTaskAction(:final title, :final dueDate):
      final created = await LocalDb.createTask(
        title: title,
        dueDate: dueDate,
        categoryId: 'personal',
        recurrenceType: TaskRecurrence.monthly.index,
      );
      LocalDb.notifyExternalChange();
      return Undo.createdTasks([created.id]);
    case SetRecurrenceAction(:final taskId, :final recurrence):
      final before = LocalDb.getTask(taskId)?.recurrenceType;
      await _setRecurrence(taskId, recurrence);
      return Undo(() => _setRecurrence(taskId, before));
    case SetReminderAction(:final minutes):
      final before = SettingsService.reminderMinutes;
      await _setReminder(minutes);
      return Undo(() => _setReminder(before));
    case RaisePriorityAction(:final taskIds):
      final before = {
        for (final id in taskIds) id: LocalDb.getTask(id)?.priorityLevel,
      };
      await _setPriorities({for (final id in taskIds) id: 2});
      return Undo(() => _setPriorities(before));
  }
}

Future<void> _setBudget(int amount) async {
  await SettingsService.setMonthlyBudget(amount);
  ExpenseDb.notifyExternalChange();
}

Future<void> _setRecurrence(String taskId, int? recurrence) async {
  await LocalDb.updateTask(id: taskId, recurrenceType: recurrence);
  LocalDb.notifyExternalChange();
}

Future<void> _setReminder(int minutes) async {
  await SettingsService.setReminderMinutes(minutes);
  await NotificationService.cancelAll();
  await NotificationService.syncTasks(LocalDb.getTasksSnapshot());
  LocalDb.notifyExternalChange();
}

Future<void> _setPriorities(Map<String, int?> levels) async {
  for (final MapEntry(key: id, value: level) in levels.entries) {
    await LocalDb.updateTask(id: id, priorityLevel: level);
  }
  LocalDb.notifyExternalChange();
}
