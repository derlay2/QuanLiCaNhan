import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'secure_boxes.dart';
import '../models/expense_model.dart';
import '../utils/new_id.dart';
import '../utils/sync_clock.dart';

/// Kho thu chi trên máy (Hive), tách riêng theo tài khoản giống [LocalDb].
/// Đồng bộ lên mạng được gắn vào qua [onChanged] và [onDeleted].
class ExpenseDb {
  ExpenseDb._();

  static const _guestBoxName = 'expenses_guest';
  static String? _userId;
  static String? _wipeOnSwitchUserId;
  static String _boxName = _guestBoxName;

  /// Gọi sau mỗi thay đổi do người dùng tạo ra trên máy này.
  static void Function(ExpenseModel expense)? onChanged;
  static void Function(String id, DateTime deletedAt)? onDeleted;

  /// Tăng lên sau mọi thay đổi (trên máy hoặc từ đồng bộ) để giao diện tải lại.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static Box<ExpenseModel> get _box => SecureBoxes.box<ExpenseModel>(_boxName);

  static String? get currentUserId => _userId;

  static void registerAdapter() {
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(ExpenseModelAdapter());
    }
  }

  /// Xoá dữ liệu chi tiêu của [uid] trên máy ngay khi người dùng chuyển khỏi tài khoản.
  /// Chỉ dùng khi mọi thay đổi đã được đồng bộ lên mạng.
  static void wipeOnSwitch(String uid) => _wipeOnSwitchUserId = uid;

  static Future<void> switchUser(String? userId) async {
    registerAdapter();
    if (_userId == userId && SecureBoxes.isOpen(_boxName)) {
      return;
    }
    if (SecureBoxes.isOpen(_boxName)) {
      await SecureBoxes.box<ExpenseModel>(_boxName).close();
    }
    final previousUserId = _userId;
    if (previousUserId != null && previousUserId == _wipeOnSwitchUserId) {
      await Hive.deleteBoxFromDisk(SecureBoxes.encryptedName(_boxName));
      _wipeOnSwitchUserId = null;
    }

    _userId = userId;
    _boxName = 'expenses_${userId ?? 'guest'}';
    await SecureBoxes.open<ExpenseModel>(_boxName);
    await _mergeGuestExpenses(userId);
    changes.value++;
  }

  /// Khoản thu chi ghi khi chưa đăng nhập được gộp vào tài khoản.
  static Future<void> _mergeGuestExpenses(String? userId) async {
    if (userId == null) {
      return;
    }
    final guestBox = await SecureBoxes.open<ExpenseModel>(_guestBoxName);
    if (guestBox.isEmpty) {
      return;
    }
    for (final expense in guestBox.values.toList()) {
      if (_box.containsKey(expense.id)) {
        continue;
      }
      final copy = expense.copy()
        ..updatedAt = SyncClock.next(expense.id, expense.updatedAt);
      await _box.put(copy.id, copy);
      onChanged?.call(copy);
    }
    await guestBox.clear();
  }

  static List<ExpenseModel> getAll() => _box.values.toList();

  static ExpenseModel? get(String id) => _box.get(id);

  /// Các khoản trong tháng chứa [month], mới nhất trước.
  static List<ExpenseModel> inMonth(DateTime month) {
    final items = _box.values
        .where(
          (expense) =>
              expense.date.year == month.year &&
              expense.date.month == month.month,
        )
        .toList();
    items.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  static Future<ExpenseModel> add({
    required int amount,
    required bool isIncome,
    required String categoryId,
    required DateTime date,
    String note = '',
  }) async {
    final now = DateTime.now();
    final expense = ExpenseModel(
      id: 'e${newId()}',
      amount: amount,
      isIncome: isIncome,
      categoryId: categoryId,
      date: date,
      createdAt: now,
      note: note.trim(),
    );
    await _save(expense);
    return expense;
  }

  static Future<void> update(ExpenseModel expense) => _save(expense);

  static Future<void> restore(ExpenseModel expense) => _save(expense);

  static Future<void> delete(String id) async {
    final expense = _box.get(id);
    await _box.delete(id);
    if (expense != null) {
      onDeleted?.call(
        id,
        SyncClock.next(id, expense.updatedAt ?? expense.createdAt),
      );
    }
    changes.value++;
  }

  static Future<void> _save(ExpenseModel expense) async {
    expense.updatedAt = SyncClock.next(expense.id, expense.updatedAt);
    await _box.put(expense.id, expense);
    onChanged?.call(expense);
    changes.value++;
  }

  /// Sửa mốc đồng bộ của một khoản. Không kích hoạt [onChanged].
  static Future<void> restamp(String id, DateTime updatedAt) async {
    final expense = _box.get(id);
    if (expense != null) {
      expense.updatedAt = updatedAt;
      await _box.put(id, expense);
    }
  }

  /// Ghi bản nhận được từ máy khác. Không kích hoạt [onChanged].
  static Future<void> putFromRemote(ExpenseModel expense) async {
    await _box.put(expense.id, expense);
    changes.value++;
  }

  /// Xóa theo yêu cầu từ máy khác. Không kích hoạt [onDeleted].
  static Future<void> deleteFromRemote(String id) async {
    await _box.delete(id);
    changes.value++;
  }

  static void notifyExternalChange() => changes.value++;
}
