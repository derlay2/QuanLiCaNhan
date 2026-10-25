import 'package:hive/hive.dart';

part 'expense_model.g.dart';

/// Một khoản thu hoặc chi. Số tiền luôn dương, tính bằng đồng.
@HiveType(typeId: 3)
class ExpenseModel extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  int amount;

  @HiveField(2, defaultValue: false)
  bool isIncome;

  @HiveField(3)
  String categoryId;

  @HiveField(4, defaultValue: '')
  String note;

  /// Ngày phát sinh khoản thu/chi.
  @HiveField(5)
  DateTime date;

  @HiveField(6)
  DateTime createdAt;

  /// Lần sửa gần nhất, dùng để chọn bản mới hơn khi đồng bộ giữa các máy.
  @HiveField(7)
  DateTime? updatedAt;

  ExpenseModel({
    required this.id,
    required this.amount,
    required this.categoryId,
    required this.date,
    required this.createdAt,
    this.isIncome = false,
    this.note = '',
    this.updatedAt,
  });

  /// Số tiền có dấu: thu là dương, chi là âm.
  int get signedAmount => isIncome ? amount : -amount;

  ExpenseModel copy() => ExpenseModel(
    id: id,
    amount: amount,
    categoryId: categoryId,
    date: date,
    createdAt: createdAt,
    isIncome: isIncome,
    note: note,
    updatedAt: updatedAt,
  );
}
