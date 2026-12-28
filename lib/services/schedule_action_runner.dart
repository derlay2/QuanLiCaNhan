import '../ai/schedule_chat.dart';
import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../utils/expense_options.dart';
import '../utils/task_options.dart';
import 'undo.dart';

/// Kết quả một lệnh của trợ lý: câu báo cho người dùng và cách hoàn tác.
/// [undo] là `null` khi không có gì để trả lại, như việc đã bị xóa từ trước.
typedef ScheduleActionResult = ({String message, Undo? undo});

/// Thực hiện hành động trợ lý đề xuất, sau khi người dùng bấm xác nhận.
class ScheduleActionRunner {
  ScheduleActionRunner._();

  static Future<ScheduleActionResult> run(ScheduleAction action) async {
    switch (action.kind) {
      case ScheduleActionKind.add:
        final ids = await addTasks(
          title: action.title,
          dueDate: action.dueDate,
          endAt: action.endAt,
          dueDates: action.dueDates,
          recurrence: action.recurrence,
          categoryId: action.categoryId ?? 'work',
        );
        return (
          message: ids.length > 1
              ? 'Đã thêm ${ids.length} việc "${action.title}".'
              : 'Đã thêm "${action.title}".',
          undo: Undo.createdTasks(ids),
        );
      case ScheduleActionKind.move:
        final before = LocalDb.getTask(action.taskId!)?.copy();
        await LocalDb.updateTask(
          id: action.taskId!,
          dueDate: action.dueDate,
          endAt: action.endAt,
        );
        return (
          message: 'Đã dời "${action.title}".',
          undo: before == null ? null : Undo.rescheduledTask(before),
        );
      case ScheduleActionKind.cancel:
        final before = LocalDb.getTask(action.taskId!)?.copy();
        await LocalDb.deleteTask(action.taskId!);
        return (
          message: 'Đã hủy "${action.title}".',
          undo: before == null ? null : Undo.deletedTask(before),
        );
      case ScheduleActionKind.money:
        final money = action.money!;
        final categoryId =
            money.categoryId ?? defaultCategoryId(isIncome: money.isIncome);
        final added = await ExpenseDb.add(
          amount: money.amount!,
          isIncome: money.isIncome,
          categoryId: categoryId,
          date: money.date ?? DateTime.now(),
          note: money.note,
        );
        return (
          message:
              'Đã ghi ${money.isIncome ? 'thu' : 'chi'} '
              '${formatMoney(money.amount!)}.',
          undo: Undo.addedExpense(added.id),
        );
    }
  }

  /// Tạo một việc, hoặc mỗi ngày một việc khi [dueDates] có nhiều ngày.
  /// Trả về mã các việc đã tạo.
  static Future<List<String>> addTasks({
    required String title,
    DateTime? dueDate,
    DateTime? endAt,
    List<DateTime> dueDates = const [],
    TaskRecurrence recurrence = TaskRecurrence.none,
    String categoryId = 'work',
  }) async {
    final dates = dueDates.isEmpty ? [dueDate] : dueDates;
    final ids = <String>[];
    for (final date in dates) {
      final task = await LocalDb.createTask(
        title: title,
        dueDate: date,
        endAt: date == null ? null : LocalDb.shiftedEnd(dueDate, endAt, date),
        categoryId: categoryId,
        recurrenceType: date == null ? 0 : recurrence.index,
      );
      ids.add(task.id);
    }
    return ids;
  }
}
