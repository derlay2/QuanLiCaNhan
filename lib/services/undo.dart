import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../models/task_model.dart';

/// Một thao tác vừa làm và cách trả dữ liệu về như trước.
///
/// Chỉ chạy được một lần, và chỉ khi vẫn ở tài khoản đã làm thao tác đó, để
/// không ghi dữ liệu của người này vào tài khoản của người khác.
class Undo {
  Undo(this._restore) : _userId = LocalDb.currentUserId;

  /// Bỏ các việc vừa tạo.
  factory Undo.createdTasks(Iterable<String> ids) {
    final created = ids.toList();
    return Undo(() async {
      for (final id in created) {
        await LocalDb.deleteTask(id);
      }
      LocalDb.notifyExternalChange();
    });
  }

  /// Đưa việc về giờ cũ. [before] là bản sao chụp trước khi đổi giờ; các phần
  /// khác của việc giữ nguyên, kể cả khi người dùng vừa sửa.
  factory Undo.rescheduledTask(TaskModel before) => Undo(() async {
    await LocalDb.updateTask(
      id: before.id,
      dueDate: before.dueDate,
      clearDueDate: before.dueDate == null,
      endAt: before.endAt,
      clearEndAt: before.endAt == null,
    );
    LocalDb.notifyExternalChange();
  });

  /// Lấy lại việc đã xóa. [before] là bản sao chụp trước khi xóa.
  factory Undo.deletedTask(TaskModel before) => Undo(() async {
    await LocalDb.restoreTask(before);
    LocalDb.notifyExternalChange();
  });

  /// Bỏ khoản thu chi vừa ghi.
  factory Undo.addedExpense(String id) => Undo(() => ExpenseDb.delete(id));

  final Future<void> Function() _restore;
  final String? _userId;
  bool _used = false;

  /// Trả về `false` khi đã dùng rồi hoặc đã đổi tài khoản.
  Future<bool> run() async {
    if (_used || LocalDb.currentUserId != _userId) {
      return false;
    }
    _used = true;
    await _restore();
    return true;
  }

  /// Hoàn tác thao tác này rồi làm thêm [more].
  Undo and(Future<void> Function() more) => Undo(() async {
    if (await run()) {
      await more();
    }
  });
}
