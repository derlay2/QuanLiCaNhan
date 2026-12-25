import '../models/expense_model.dart';
import '../utils/vietnamese_text.dart';

/// Dự báo tổng chi của tháng hiện tại, học từ ba tháng trước.
///
/// Khoản cố định (tiền nhà, wifi) chỉ tính một lần, không nhân lên theo ngày.
/// Phần chi hằng ngày trộn mức của tháng này với mức quen thuộc: đầu tháng ít
/// dữ liệu thì dựa nhiều vào các tháng trước.
class SpendingForecast {
  const SpendingForecast({
    required this.total,
    required this.perDay,
    required this.upcomingFixed,
  });

  /// Tổng chi dự báo tới cuối tháng, gồm cả phần đã chi.
  final int total;

  /// Mức chi hằng ngày dự báo, không tính khoản cố định.
  final int perDay;

  /// Khoản cố định quen thuộc mà tháng này chưa thấy.
  final int upcomingFixed;

  /// Số ngày "tin" vào mức cũ khi trộn.
  static const _priorDays = 7;

  static int _month(DateTime d) => d.year * 12 + d.month - 1;

  static String _key(ExpenseModel e) =>
      '${e.categoryId}|${foldVietnamese(e.note).replaceAll(RegExp(r'[^a-z ]'), '').trim()}';

  factory SpendingForecast.of(Iterable<ExpenseModel> expenses, DateTime now) {
    final current = _month(now);
    final months = <int, Map<String, List<int>>>{};
    for (final e in expenses) {
      final month = _month(e.date);
      if (e.isIncome || month > current || month < current - 3) {
        continue;
      }
      ((months[month] ??= {})[_key(e)] ??= []).add(e.amount);
    }
    final thisMonth = months.remove(current) ?? {};

    // Cố định: cùng tên, mỗi tháng đúng một lần, có ở ít nhất hai tháng trước,
    // số tiền lệch nhau không quá 30%.
    final fixed = <String, int>{};
    for (final key in {for (final m in months.values) ...m.keys}) {
      final seen = [for (final m in months.values) ?m[key]];
      if (key.endsWith('|') ||
          seen.length < 2 ||
          seen.any((amounts) => amounts.length != 1)) {
        continue;
      }
      final amounts = [for (final s in seen) s.single]..sort();
      if (amounts.first >= amounts.last * 0.7) {
        fixed[key] = amounts.reduce((a, b) => a + b) ~/ amounts.length;
      }
    }

    int sum(Iterable<int> values) => values.fold(0, (a, b) => a + b);
    int daily(Map<String, List<int>> month) => sum([
      for (final e in month.entries)
        if (!fixed.containsKey(e.key)) sum(e.value),
    ]);

    final spent = sum([for (final amounts in thisMonth.values) sum(amounts)]);
    final spentDaily = daily(thisMonth);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final usual = months.isEmpty
        ? null
        : sum(months.values.map(daily)) / (months.length * 30.4);
    final perDay = usual == null
        ? spentDaily / now.day
        : (spentDaily + usual * _priorDays) / (now.day + _priorDays);
    final upcoming = sum([
      for (final e in fixed.entries)
        if (!thisMonth.containsKey(e.key)) e.value,
    ]);
    return SpendingForecast(
      total: (spent + upcoming + perDay * (daysInMonth - now.day)).round(),
      perDay: perDay.round(),
      upcomingFixed: upcoming,
    );
  }
}
