import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../utils/backup_codec.dart';
import '../utils/sync_clock.dart';
import 'habit_repository.dart';
import 'settings_service.dart';

/// Kết quả khôi phục: số mục được ghi vào và số mục giữ nguyên.
class RestoreResult {
  const RestoreResult({
    required this.tasksRestored,
    required this.tasksKept,
    required this.expensesRestored,
    required this.expensesKept,
    this.restoredPersonal = const [],
  });

  final int tasksRestored;
  final int tasksKept;
  final int expensesRestored;
  final int expensesKept;

  /// Phần cá nhân đã khôi phục: "ngân sách", "hồ sơ sức khỏe", "thói quen".
  final List<String> restoredPersonal;
}

/// Xuất và khôi phục công việc, chi tiêu, ngân sách, hồ sơ sức khỏe và thói quen.
///
/// Khôi phục là gộp theo `id`: mục chưa có trên máy được thêm, mục đã có chỉ
/// bị ghi đè khi bản sao lưu có `updatedAt` mới hơn. Không xóa gì trên máy.
///
/// Khôi phục là một thay đổi mới của người dùng, nên bản ghi nhận mốc thời gian
/// hiện tại. Giữ mốc cũ thì lệnh xóa trước đó trên máy chủ sẽ thắng và mục vừa
/// khôi phục lại biến mất.
class BackupService {
  BackupService._();

  static String exportContent({DateTime? now}) {
    return BackupCodec.encode(
      tasks: LocalDb.getAllTasks(),
      expenses: ExpenseDb.getAll(),
      monthlyBudget: SettingsService.monthlyBudget,
      healthProfile: SettingsService.healthProfile,
      habits: [
        for (final habit in HabitRepository.habits.value)
          (id: habit.id, name: habit.name, days: habit.days),
      ],
      now: now,
    );
  }

  static Future<RestoreResult> restore(BackupData data) async {
    var tasksRestored = 0;
    var tasksKept = 0;
    for (final task in data.tasks) {
      final existing = LocalDb.getTask(task.id);
      if (existing != null &&
          !_isNewer(
            task.updatedAt,
            task.createdAt,
            existing.updatedAt,
            existing.createdAt,
          )) {
        tasksKept++;
        continue;
      }
      // Tệp sao lưu không có tệp đính kèm: giữ nguyên tệp của bản đang có.
      task.attachmentMetadataAvailable = false;
      task.updatedAt = SyncClock.next(task.id, task.updatedAt);
      await LocalDb.putFromRemote(task);
      LocalDb.onTaskChanged?.call(task);
      tasksRestored++;
    }

    var expensesRestored = 0;
    var expensesKept = 0;
    for (final expense in data.expenses) {
      final existing = ExpenseDb.get(expense.id);
      if (existing != null &&
          !_isNewer(
            expense.updatedAt,
            expense.createdAt,
            existing.updatedAt,
            existing.createdAt,
          )) {
        expensesKept++;
        continue;
      }
      expense.updatedAt = SyncClock.next(expense.id, expense.updatedAt);
      await ExpenseDb.putFromRemote(expense);
      ExpenseDb.onChanged?.call(expense);
      expensesRestored++;
    }

    return RestoreResult(
      tasksRestored: tasksRestored,
      tasksKept: tasksKept,
      expensesRestored: expensesRestored,
      expensesKept: expensesKept,
      restoredPersonal: await _restorePersonal(data),
    );
  }

  /// Ngân sách và hồ sơ sức khỏe không có mốc thời gian để so bản nào mới hơn,
  /// nên chỉ điền khi máy chưa có. Thói quen thì gộp các ngày đã đánh dấu.
  static Future<List<String>> _restorePersonal(BackupData data) async {
    final restored = <String>[];
    if (data.monthlyBudget > 0 && SettingsService.monthlyBudget == 0) {
      await SettingsService.setMonthlyBudget(data.monthlyBudget);
      restored.add('ngân sách');
    }
    final profile = data.healthProfile;
    if (profile != null && SettingsService.healthProfile == null) {
      await SettingsService.saveHealthProfile(profile);
      restored.add('hồ sơ sức khỏe');
    }
    var habitsChanged = false;
    for (final habit in data.habits) {
      habitsChanged |= await HabitRepository.merge(
        habit.id,
        habit.name,
        habit.days,
      );
    }
    if (habitsChanged) {
      restored.add('thói quen');
    }
    return restored;
  }

  static bool _isNewer(
    DateTime? backupUpdated,
    DateTime backupCreated,
    DateTime? existingUpdated,
    DateTime existingCreated,
  ) {
    final backupTime = backupUpdated ?? backupCreated;
    final existingTime = existingUpdated ?? existingCreated;
    return backupTime.isAfter(existingTime);
  }
}
