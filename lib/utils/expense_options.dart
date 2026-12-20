import 'package:flutter/material.dart';

import 'vietnamese_text.dart';

class ExpenseCategory {
  const ExpenseCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    this.isIncome = false,
    this.keywords = const [],
  });

  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final bool isIncome;

  /// Từ khóa để đoán danh mục khi nhập nhanh (viết thường, có dấu).
  final List<String> keywords;
}

const expenseCategories = [
  ExpenseCategory(
    id: 'food',
    label: 'Ăn uống',
    icon: Icons.restaurant_rounded,
    color: Color(0xFFE07A2E),
    keywords: [
      'ăn',
      'cơm',
      'phở',
      'bún',
      'bánh',
      'cà phê',
      'cafe',
      'coffee',
      'trà sữa',
      'trà',
      'nước uống',
      'đồ ăn',
      'nhậu',
      'bia',
      'lẩu',
      'nướng',
      'trưa',
      'sáng',
      'tối',
      'snack',
      'kem',
      'mì',
    ],
  ),
  ExpenseCategory(
    id: 'transport',
    label: 'Di chuyển',
    icon: Icons.directions_car_rounded,
    color: Color(0xFF3B7DD8),
    keywords: [
      'xăng',
      'grab',
      'taxi',
      'xe',
      'gửi xe',
      'vé',
      'bus',
      'máy bay',
      'tàu',
      'sửa xe',
      'rửa xe',
    ],
  ),
  ExpenseCategory(
    id: 'shopping',
    label: 'Mua sắm',
    icon: Icons.shopping_bag_rounded,
    color: Color(0xFFB9479B),
    keywords: [
      'mua',
      'quần',
      'áo',
      'giày',
      'dép',
      'túi',
      'shopee',
      'lazada',
      'tiki',
      'siêu thị',
      'đồ dùng',
      'mỹ phẩm',
    ],
  ),
  ExpenseCategory(
    id: 'bills',
    label: 'Hóa đơn',
    icon: Icons.receipt_long_rounded,
    color: Color(0xFF607D8B),
    keywords: [
      'tiền điện',
      'tiền nước',
      'điện',
      'internet',
      'wifi',
      'mạng',
      'điện thoại',
      'nạp card',
      'thuê nhà',
      'tiền nhà',
      'tiền phòng',
      'gas',
      'hóa đơn',
    ],
  ),
  ExpenseCategory(
    id: 'entertainment',
    label: 'Giải trí',
    icon: Icons.movie_rounded,
    color: Color(0xFF7B4B94),
    keywords: [
      'phim',
      'game',
      'karaoke',
      'du lịch',
      'netflix',
      'spotify',
      'youtube',
      'concert',
      'đi chơi',
    ],
  ),
  ExpenseCategory(
    id: 'health',
    label: 'Sức khỏe',
    icon: Icons.favorite_rounded,
    color: Color(0xFFC64B3C),
    keywords: ['thuốc', 'khám', 'bệnh viện', 'gym', 'nha khoa', 'bảo hiểm'],
  ),
  ExpenseCategory(
    id: 'education',
    label: 'Học tập',
    icon: Icons.school_rounded,
    color: Color(0xFFB56B1F),
    keywords: ['sách', 'học phí', 'khóa học', 'học', 'vở', 'bút'],
  ),
  ExpenseCategory(
    id: 'other_expense',
    label: 'Khác',
    icon: Icons.more_horiz_rounded,
    color: Color(0xFF8A8A8A),
  ),
  ExpenseCategory(
    id: 'salary',
    label: 'Lương',
    icon: Icons.payments_rounded,
    color: Color(0xFF25855A),
    isIncome: true,
    keywords: ['lương', 'luong'],
  ),
  ExpenseCategory(
    id: 'bonus',
    label: 'Thưởng',
    icon: Icons.card_giftcard_rounded,
    color: Color(0xFF2F9E8F),
    isIncome: true,
    keywords: ['thưởng', 'thuong', 'được cho', 'lì xì', 'quà'],
  ),
  ExpenseCategory(
    id: 'business',
    label: 'Kinh doanh',
    icon: Icons.storefront_rounded,
    color: Color(0xFF4C8C2B),
    isIncome: true,
    keywords: ['bán', 'lãi', 'hoa hồng', 'freelance', 'làm thêm'],
  ),
  ExpenseCategory(
    id: 'other_income',
    label: 'Thu khác',
    icon: Icons.savings_rounded,
    color: Color(0xFF3C8D5A),
    isIncome: true,
  ),
];

List<ExpenseCategory> categoriesFor({required bool isIncome}) =>
    expenseCategories.where((c) => c.isIncome == isIncome).toList();

ExpenseCategory expenseCategoryFor(String id) => expenseCategories.firstWhere(
  (category) => category.id == id,
  orElse: () => expenseCategories.firstWhere((c) => c.id == 'other_expense'),
);

String defaultCategoryId({required bool isIncome}) =>
    isIncome ? 'other_income' : 'other_expense';

/// 1234567 -> "1.234.567 đ".
String formatMoney(int amount, {bool withSign = false}) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  final sign = amount < 0
      ? '-'
      : withSign && amount > 0
      ? '+'
      : '';
  return '$sign$buffer đ';
}

/// 1500000 -> "1,5tr", 35000 -> "35k" (dùng cho nhãn ngắn).
String formatMoneyShort(int amount) {
  final value = amount.abs();
  String trim(double v) {
    final text = v.toStringAsFixed(1);
    return (text.endsWith('.0') ? text.substring(0, text.length - 2) : text)
        .replaceAll('.', ',');
  }

  final sign = amount < 0 ? '-' : '';
  if (value >= 1000000) {
    return '$sign${trim(value / 1000000)}tr';
  }
  if (value >= 1000) {
    return '$sign${trim(value / 1000)}k';
  }
  return '$sign$value';
}

class ParsedExpense {
  const ParsedExpense({
    required this.note,
    this.amount,
    this.isIncome = false,
    this.categoryId,
    this.date,
  });

  final String note;
  final int? amount;
  final bool isIncome;
  final String? categoryId;
  final DateTime? date;
}

/// Phân tích câu nhập nhanh như "cà phê 35k", "lương 15tr", "đổ xăng 1tr2
/// hôm qua" để lấy số tiền, loại thu/chi, danh mục và ngày.
class ExpenseTextParser {
  ExpenseTextParser._();

  static const _start = r'(?<![\p{L}\p{N}])';
  static const _end = r'(?![\p{L}\p{N}])';

  static final _incomeWords = RegExp(
    '$_start(?:lương|luong|thưởng|thuong|nhận|được cho|thu nhập|lì xì|'
    'bán được|lãi|hoa hồng)$_end',
    caseSensitive: false,
    unicode: true,
  );

  static ParsedExpense parse(String input, {DateTime? now}) {
    final today = now ?? DateTime.now();
    var text = input.trim();

    // "1tr2", "2tr5" = 1,2 triệu, 2,5 triệu.
    final millionShort = RegExp(
      '$_start(\\d+)\\s*(?:tr|triệu|trieu|củ|cu)\\s*(\\d)$_end',
      caseSensitive: false,
      unicode: true,
    );
    final amountPattern = RegExp(
      '$_start(\\d+(?:[.,]\\d+)*)\\s*'
      '(k|nghìn|nghin|ngàn|ngan|tr|triệu|trieu|củ|cu|m|đ|d|vnd|vnđ)?$_end',
      caseSensitive: false,
      unicode: true,
    );

    int? amount;
    final short = millionShort.firstMatch(text);
    if (short != null) {
      amount =
          int.parse(short.group(1)!) * 1000000 +
          int.parse(short.group(2)!) * 100000;
      text = text.replaceRange(short.start, short.end, ' ');
    } else {
      // Ưu tiên số có đơn vị tiền ("tháng 9 15tr" -> 15tr); nếu không có thì
      // lấy số cuối cùng trong câu.
      final matches = amountPattern
          .allMatches(text)
          .where((m) => (_amountValue(m.group(1)!, m.group(2)) ?? 0) > 0)
          .toList();
      final chosen =
          matches.where((m) => m.group(2) != null).firstOrNull ??
          matches.lastOrNull;
      if (chosen != null) {
        amount = _amountValue(chosen.group(1)!, chosen.group(2));
        text = text.replaceRange(chosen.start, chosen.end, ' ');
      }
    }

    DateTime? date;
    final dayPattern = RegExp(
      '$_start(hôm qua|hom qua|hôm kia|hom kia|hôm nay|hom nay)$_end',
      caseSensitive: false,
      unicode: true,
    );
    final dayMatch = dayPattern.firstMatch(text);
    if (dayMatch != null) {
      final phrase = dayMatch.group(1)!.toLowerCase();
      final offset = phrase.contains('qua')
          ? 1
          : phrase.contains('kia')
          ? 2
          : 0;
      date = DateTime(today.year, today.month, today.day - offset);
      text = text.replaceRange(dayMatch.start, dayMatch.end, ' ');
    }

    final lower = text.toLowerCase();
    // So khớp từ khóa không phân biệt dấu: "Ca phe" và "cà phê" đều thuộc Ăn uống.
    final folded = foldVietnamese(text);
    final isIncome = _incomeWords.hasMatch(lower);
    // Chọn danh mục có từ khóa khớp dài nhất, ví dụ "mua sách" thuộc Học tập
    // vì "sách" cụ thể hơn "mua". Nếu dài bằng nhau, lấy từ đứng sau.
    String? categoryId;
    var bestLength = 0;
    var bestPosition = -1;
    for (final category in categoriesFor(isIncome: isIncome)) {
      for (final keyword in category.keywords) {
        final match = RegExp(
          '$_start${RegExp.escape(foldVietnamese(keyword))}$_end',
          caseSensitive: false,
          unicode: true,
        ).firstMatch(folded);
        if (match == null) {
          continue;
        }
        final better =
            keyword.length > bestLength ||
            (keyword.length == bestLength && match.start > bestPosition);
        if (better) {
          categoryId = category.id;
          bestLength = keyword.length;
          bestPosition = match.start;
        }
      }
    }

    var note = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    note = note.replaceAll(RegExp(r'^[,.;:\-]+|[,.;:\-]+$'), '').trim();
    if (note.isNotEmpty) {
      note = note[0].toUpperCase() + note.substring(1);
    }

    return ParsedExpense(
      note: note,
      amount: amount,
      isIncome: isIncome,
      categoryId: categoryId,
      date: date,
    );
  }

  static int? _amountValue(String number, String? unit) {
    final normalizedUnit = unit?.toLowerCase();
    final multiplier = switch (normalizedUnit) {
      'k' || 'nghìn' || 'nghin' || 'ngàn' || 'ngan' => 1000,
      'tr' || 'triệu' || 'trieu' || 'củ' || 'cu' || 'm' => 1000000,
      _ => 1,
    };

    // "50.000" hay "1,200,000": dấu phân cách hàng nghìn.
    if (RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(number) && multiplier == 1) {
      return int.parse(number.replaceAll(RegExp('[.,]'), ''));
    }
    final value = double.tryParse(number.replaceAll(',', '.'));
    if (value == null) {
      return null;
    }
    // Số trơn nhỏ như "35" không có đơn vị thường là nghìn đồng.
    if (multiplier == 1 && value < 1000) {
      return (value * 1000).round();
    }
    return (value * multiplier).round();
  }
}
