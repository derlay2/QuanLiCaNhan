import '../models/expense_model.dart';
import '../utils/vietnamese_text.dart';
import 'personal_memory.dart';

/// Khoản cố định quen thuộc mà tháng này chưa thấy ghi.
class FixedCost {
  const FixedCost(this._key, this.note, this.amount);

  final String _key;
  final String note;
  final int amount;

  /// Người dùng báo không còn trả khoản này nữa, ví dụ đã chuyển trọ. Ghi lại
  /// khoản cùng tên sau lúc này thì app tính lại từ đầu.
  Future<void> end({DateTime? now}) =>
      PersonalMemory.forget(PersonalMemory.fixedCostTopic(_key), now: now);

  Future<void> resume() =>
      PersonalMemory.remember(PersonalMemory.fixedCostTopic(_key));
}

/// Dự báo tổng chi của tháng hiện tại, học từ ba tháng trước.
///
/// Khoản cố định (tiền nhà, wifi) chỉ tính một lần, không nhân lên theo ngày.
/// Phần chi hằng ngày trộn mức của tháng này với mức quen thuộc: đầu tháng ít
/// dữ liệu thì dựa nhiều vào các tháng trước. Khoản lớn một lần (học phí, mua
/// laptop) vẫn nằm trong tổng đã chi nhưng không kéo mức chi hằng ngày lên.
class SpendingForecast {
  const SpendingForecast({
    required this.total,
    required this.perDay,
    required this.upcoming,
    required this.spent,
    required this.everydayToday,
    required this.daysLeft,
  });

  /// Tổng chi dự báo tới cuối tháng, gồm cả phần đã chi.
  final int total;

  /// Mức chi hằng ngày dự báo, không tính khoản cố định.
  final int perDay;

  final List<FixedCost> upcoming;

  int get upcomingFixed => upcoming.fold(0, (sum, cost) => sum + cost.amount);

  /// Đã chi trong tháng, tính cả hôm nay.
  final int spent;

  /// Phần chi thường ngày của hôm nay, không tính tiền trọ hay học phí.
  final int everydayToday;

  /// Số ngày còn lại của tháng, tính cả hôm nay.
  final int daysLeft;

  /// Còn nên chi bao nhiêu hôm nay để cả tháng không vượt [budget]: chia đều
  /// phần còn lại sau khi chừa khoản cố định chưa trả. Âm là đã chi quá.
  int leftToday(int budget) {
    final available = budget - spent - upcomingFixed + everydayToday;
    return (available / daysLeft).floor() - everydayToday;
  }

  /// Số ngày "tin" vào mức cũ khi trộn.
  static const _priorDays = 7;

  /// Khoản lớn một lần: hơn 10 lần khoản thường gặp và hơn cả tuần chi thường.
  static const _timesTypical = 10;
  static const _daysOfSpending = 7;
  static const _minSamples = 3;

  /// Người mới chưa có tháng nào để so, một món lớn bị nhân lên cả tháng, nên
  /// chỉ cần hơn 5 lần là đã tách riêng.
  static const _timesTypicalNew = 5;
  static const _daysOfSpendingNew = 5;

  static int _month(DateTime d) => d.year * 12 + d.month - 1;

  static String _key(ExpenseModel e) =>
      '${e.categoryId}|${foldVietnamese(e.note).replaceAll(RegExp(r'[^a-z ]'), '').trim()}';

  /// Khoản ghi trước lúc người dùng báo thôi trả.
  static bool isEnded(ExpenseModel e) {
    final at = PersonalMemory.forgottenAt(
      PersonalMemory.fixedCostTopic(_key(e)),
    );
    return at != null && !e.date.isAfter(at);
  }

  factory SpendingForecast.of(Iterable<ExpenseModel> expenses, DateTime now) {
    final current = _month(now);
    final months = <int, Map<String, List<int>>>{};
    final notes = <String, String>{};
    var endedThisMonth = 0;
    for (final e in expenses) {
      final month = _month(e.date);
      if (e.isIncome || month > current || month < current - 3) {
        continue;
      }
      if (isEnded(e)) {
        endedThisMonth += month == current ? e.amount : 0;
        continue;
      }
      notes[_key(e)] = e.note;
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
    final everyday = {
      for (final key in {
        for (final m in [thisMonth, ...months.values]) ...m.keys,
      })
        if (!fixed.containsKey(key))
          key: [
            for (final m in [thisMonth, ...months.values]) ...?m[key],
          ],
    };
    final isOneOff = _oneOffTest(
      everyday,
      now.day + months.length * 30.4,
      isNew: months.isEmpty,
    );
    int daily(Map<String, List<int>> month) => sum([
      for (final e in month.entries)
        if (!fixed.containsKey(e.key))
          sum(e.value.where((amount) => !isOneOff(e.key, amount))),
    ]);

    final spent =
        endedThisMonth +
        sum([for (final amounts in thisMonth.values) sum(amounts)]);
    final spentDaily = daily(thisMonth);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final usual = months.isEmpty
        ? null
        : sum(months.values.map(daily)) / (months.length * 30.4);
    final perDay = usual == null
        ? spentDaily / now.day
        : (spentDaily + usual * _priorDays) / (now.day + _priorDays);
    final upcoming = [
      for (final e in fixed.entries)
        if (!thisMonth.containsKey(e.key))
          FixedCost(e.key, notes[e.key]!, e.value),
    ];
    final reserved = sum(upcoming.map((cost) => cost.amount));
    // Người mới có một hai khoản thì chưa biết khoản nào là lớn bất thường, nên
    // mọi khoản hôm nay đều tính vào phần đã chi.
    final knowsTypical =
        everyday.values.fold(0, (n, amounts) => n + amounts.length) >=
        _minSamples;
    final everydayToday = sum([
      for (final e in expenses)
        if (!e.isIncome &&
            _month(e.date) == current &&
            e.date.day == now.day &&
            !fixed.containsKey(_key(e)) &&
            !isEnded(e) &&
            !(knowsTypical && isOneOff(_key(e), e.amount)))
          e.amount,
    ]);
    return SpendingForecast(
      total: (spent + reserved + perDay * (daysInMonth - now.day)).round(),
      perDay: perDay.round(),
      upcoming: upcoming,
      spent: spent,
      everydayToday: everydayToday,
      daysLeft: daysInMonth - now.day + 1,
    );
  }

  /// Hàm cho biết một khoản có phải khoản lớn một lần hay không. [everyday] là
  /// các khoản theo tên, đã trừ khoản cố định, trong [days] ngày.
  static bool Function(String key, int amount) _oneOffTest(
    Map<String, List<int>> everyday,
    double days, {
    required bool isNew,
  }) {
    final amounts = [for (final list in everyday.values) ...list]..sort();
    if (amounts.length < _minSamples) {
      // Một hai khoản thì chưa biết mức chi thường ngày là bao nhiêu.
      return (_, _) => true;
    }
    final typical =
        amounts[(amounts.length - 1) ~/ 2] *
        (isNew ? _timesTypicalNew : _timesTypical);
    final daysOfSpending = isNew ? _daysOfSpendingNew : _daysOfSpending;
    final perDay =
        amounts.where((a) => a <= typical).fold(0, (a, b) => a + b) / days;
    return (key, amount) =>
        amount > typical &&
        amount > perDay * daysOfSpending &&
        // Từ ba lần cỡ đó thì là thói quen, như đi chợ lớn mỗi tuần.
        everyday[key]!.where((other) => other * 2 >= amount).length < 3;
  }
}
