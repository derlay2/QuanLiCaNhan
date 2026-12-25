import '../ai/schedule_chat.dart';
import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../utils/expense_options.dart';
import '../utils/task_options.dart';

/// Thực hiện hành động trợ lý đề xuất, sau khi người dùng bấm xác nhận.
class ScheduleActionRunner {
  ScheduleActionRunner._();

  /// Trả về câu báo kết quả.
  static Future<String> run(ScheduleAction action) async {
    switch (action.kind) {
      case ScheduleActionKind.add:
        final count = await addTasks(
          title: action.title,
          dueDate: action.dueDate,
          endAt: action.endAt,
          dueDates: action.dueDates,
          recurrence: action.recurrence,
          categoryId: action.categoryId ?? 'work',
        );
        return count > 1
            ? 'Đã thêm $count việc "${action.title}".'
            : 'Đã thêm "${action.title}".';
      case ScheduleActionKind.move:
        await LocalDb.updateTask(
          id: action.taskId!,
          dueDate: action.dueDate,
          endAt: action.endAt,
        );
        return 'Đã dời "${action.title}".';
      case ScheduleActionKind.cancel:
        await LocalDb.deleteTask(action.taskId!);
        return 'Đã hủy "${action.title}".';
      case ScheduleActionKind.money:
        final money = action.money!;
        final categoryId =
            money.categoryId ?? defaultCategoryId(isIncome: money.isIncome);
        await ExpenseDb.add(
          amount: money.amount!,
          isIncome: money.isIncome,
          categoryId: categoryId,
          date: money.date ?? DateTime.now(),
          note: money.note,
        );
        return 'Đã ghi ${money.isIncome ? 'thu' : 'chi'} '
            '${formatMoney(money.amount!)}.';
    }
  }

  /// Tạo một việc, hoặc mỗi ngày một việc khi [dueDates] có nhiều ngày.
  /// Trả về số việc đã tạo.
  static Future<int> addTasks({
    required String title,
    DateTime? dueDate,
    DateTime? endAt,
    List<DateTime> dueDates = const [],
    TaskRecurrence recurrence = TaskRecurrence.none,
    String categoryId = 'work',
  }) async {
    final dates = dueDates.isEmpty ? [dueDate] : dueDates;
    for (final date in dates) {
      await LocalDb.createTask(
        title: title,
        dueDate: date,
        endAt: date == null ? null : LocalDb.shiftedEnd(dueDate, endAt, date),
        categoryId: categoryId,
        recurrenceType: date == null ? 0 : recurrence.index,
      );
    }
    return dates.length;
  }
}
