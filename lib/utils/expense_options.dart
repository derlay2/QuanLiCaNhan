import 'package:flutter/material.dart';

import 'vietnamese_number.dart';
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

  static final _nonIncomeCompounds = RegExp(
    '$_start(?:lương thực|luong thuc|thưởng thức|thuong thuc)$_end',
    caseSensitive: false,
    unicode: true,
  );

  /// Từ mở đầu không cho biết tiền vào hay ra.
  static const _fillers = {'tôi', 'mình', 'đã', 'vừa', 'mới', 'tiền'};

  /// Câu bắt đầu bằng các động từ này là tiền đi ra.
  static const _payingFirst = [
    'trả',
    'mua',
    'đóng',
    'nộp',
    'chi',
    'nạp',
    'thuê',
    'phát',
    'biếu',
    'tặng',
    'mừng',
    'cho',
    'gửi',
    'góp',
    'ủng hộ',
  ];
  static const _receiving = [
    'hoàn tiền',
    'bán được',
    'cho thuê',
    'thu nhập',
    'thu tiền',
    'thu nợ',
    'nhận lương',
    'nhận thưởng',
    'nhận tiền',
    'nhận lì xì',
    'nhận lãi',
    'nhận hoa hồng',
    'nhận học bổng',
    'nhận chuyển khoản',
  ];
  static const _givers = {
    'mẹ',
    'má',
    'bố',
    'ba',
    'ông',
    'bà',
    'cô',
    'chú',
    'bác',
    'dì',
    'cậu',
    'anh',
    'chị',
    'em',
    'bạn',
    'sếp',
    'công',
    'khách',
    'con',
  };
  static const _giving = [
    'cho',
    'tặng',
    'biếu',
    'trả',
    'chuyển',
    'lì xì',
    'mừng',
    'thưởng',
    'hoàn',
  ];
  static const _paying = [
    'trả',
    'mua',
    'đóng',
    'nộp',
    'cho',
    'tặng',
    'biếu',
    'mừng',
    'nhận hàng',
    'nhận đơn',
    'nhận đồ',
    'thuê',
    'phát',
    'nạp',
    'ủng hộ',
    'quyên góp',
    'sửa',
    'đặt',
    'lãi vay',
  ];
  static const _incomeNouns = [
    'lương',
    'thưởng',
    'nhận',
    'lì xì',
    'lãi',
    'hoa hồng',
    'học bổng',
    'phụ cấp',
    'trợ cấp',
    'bán hàng',
    'làm thêm',
    'freelance',
  ];

  /// Đoán tiền vào hay ra từ ai làm gì, không chỉ từ một danh từ: "trả lương"
  /// là chi, "nhận lương" là thu, "được bạn trả nợ" là thu.
  static bool _isIncome(String text) {
    // "lương thực", "thưởng thức" không liên quan tới lương, thưởng.
    var words = VietnameseWords(text.replaceAll(_nonIncomeCompounds, ' '));
    while (words.words.isNotEmpty &&
        _fillers.any((filler) => words.indexOf(filler) == 0)) {
      words = VietnameseWords(words.words.skip(1).join(' '));
    }
    if (words.words.isEmpty) {
      return false;
    }

    bool startsWith(String phrase) => words.indexOf(phrase) == 0;
    bool givesWithin(int from, int count) {
      final next = VietnameseWords(
        words.words.skip(from).take(count).join(' '),
      );
      return next.containsAny(_giving);
    }

    if (_payingFirst.any(startsWith) && !startsWith('cho thuê')) {
      return false;
    }
    if (words.containsAny(_receiving) || startsWith('bán')) {
      return true;
    }
    final passive = words.indexOf('được');
    if (passive != -1 && givesWithin(passive + 1, 4)) {
      return true;
    }
    if (_givers.any(startsWith) && givesWithin(1, 3)) {
      return true;
    }
    return !words.containsAny(_paying) && words.containsAny(_incomeNouns);
  }

  static final _slashDate = RegExp(
    '$_start(?:(?:ngày|ngay)\\s+)?(\\d{1,2})/(\\d{1,2})(?:/(\\d{4}|\\d{2}))?$_end',
    caseSensitive: false,
    unicode: true,
  );
  static final _dayOnly = RegExp(
    '$_start(?:ngày|ngay)\\s+(\\d{1,2})'
    '(?:\\s+(?:tháng|thang)\\s+(\\d{1,2}))?$_end',
    caseSensitive: false,
    unicode: true,
  );

  /// Khoản đã ghi thường thuộc quá khứ: "28/12" nói ngày 24/12 là năm trước.
  static DateTime? _pastDate(int day, int? month, int? year, DateTime today) {
    DateTime? valid(int y, int m) {
      final date = DateTime(y, m, day);
      return date.day == day && date.month == DateTime(y, m).month
          ? date
          : null;
    }

    if (month != null && (month < 1 || month > 12)) {
      return null;
    }
    if (year != null) {
      return valid(year, month!);
    }
    final end = DateTime(today.year, today.month, today.day);
    for (var back = 0; back <= 8; back++) {
      final candidate = month == null
          ? valid(today.year, today.month - back)
          : valid(today.year - back, month);
      if (candidate != null && !candidate.isAfter(end)) {
        return candidate;
      }
    }
    return null;
  }

  static final _amountPattern = RegExp(
    '$_start(\\d+(?:[.,]\\d+)*)\\s*'
    '(?:(k|nghìn|nghin|ngàn|ngan|tr|triệu|trieu|củ|cu|m|đ|d|vnd|vnđ)'
    '(?:\\s*(\\d{1,3}))?(?:\\s+(rưỡi|ruoi))?)?$_end',
    caseSensitive: false,
    unicode: true,
  );

  /// Số đứng sau các từ này không phải tiền: "lương tháng 12".
  static final _numberLabelBefore = RegExp(
    '$_start(?:tháng|thang|thứ|thu|năm|nam|lớp|lop|quận|quan|kỳ|ky|số|so)\\s+\$',
    caseSensitive: false,
    unicode: true,
  );

  /// Có các từ này thì hai số tiền không phải để cộng lại.
  static final _notAddition = RegExp(
    '$_start(?:giảm|giam|cọc|coc|còn|trừ|thối|trả trước|tra truoc|nợ)$_end',
    caseSensitive: false,
    unicode: true,
  );

  /// [isIncome] do người dùng chọn thì được dùng thay cho phần đoán.
  static ParsedExpense parse(String input, {DateTime? now, bool? isIncome}) {
    final today = now ?? DateTime.now();
    var text = input.trim();

    // Lấy ngày trước, để "20/12" không bị đọc thành số tiền.
    DateTime? date;
    final dayPattern = RegExp(
      '$_start(hôm qua|hom qua|hôm kia|hom kia|hôm nay|hom nay)$_end',
      caseSensitive: false,
      unicode: true,
    );
    final dayMatch = dayPattern.firstMatch(text);
    final calendarMatch =
        _slashDate.firstMatch(text) ?? _dayOnly.firstMatch(text);
    if (dayMatch != null) {
      final phrase = dayMatch.group(1)!.toLowerCase();
      final offset = phrase.contains('qua')
          ? 1
          : phrase.contains('kia')
          ? 2
          : 0;
      date = DateTime(today.year, today.month, today.day - offset);
      text = text.replaceRange(dayMatch.start, dayMatch.end, ' ');
    } else if (calendarMatch != null) {
      final yearText = calendarMatch.groupCount >= 3
          ? calendarMatch.group(3)
          : null;
      date = _pastDate(
        int.parse(calendarMatch.group(1)!),
        int.tryParse(calendarMatch.group(2) ?? ''),
        yearText == null
            ? null
            : int.parse(yearText) + (yearText.length == 2 ? 2000 : 0),
        today,
      );
      if (date != null) {
        text = text.replaceRange(calendarMatch.start, calendarMatch.end, ' ');
      }
    }

    text = replaceSpelledMoney(text);
    int? amount;
    final matches = _amountPattern
        .allMatches(text)
        .where((m) => (_amountOf(m) ?? 0) > 0)
        .where(
          (m) =>
              m.group(2) != null ||
              !_numberLabelBefore.hasMatch(text.substring(0, m.start)),
        )
        .toList();
    // Ưu tiên số có đơn vị tiền ("tháng 9 15tr" -> 15tr); nếu không có thì
    // lấy số cuối cùng trong câu.
    final withUnit = matches.where((m) => m.group(2) != null).toList();
    if (withUnit.length > 1 && _isList(text, withUnit)) {
      // "Cà phê 35k, bánh mì 20k": ghi một khoản bằng tổng.
      amount = withUnit.fold(0, (sum, m) => sum! + _amountOf(m)!);
      for (final match in withUnit.reversed) {
        text = text.replaceRange(match.start, match.end, ' ');
      }
    } else {
      final chosen = withUnit.firstOrNull ?? matches.lastOrNull;
      if (chosen != null) {
        amount = _amountOf(chosen);
        text = text.replaceRange(chosen.start, chosen.end, ' ');
      }
    }

    final income = isIncome ?? _isIncome(text);
    final words = VietnameseWords(text);
    // Chọn danh mục có từ khóa khớp dài nhất, ví dụ "mua sách" thuộc Học tập
    // vì "sách" cụ thể hơn "mua". Nếu dài bằng nhau, lấy từ đứng sau.
    String? categoryId;
    var bestLength = 0;
    var bestPosition = -1;
    for (final category in categoriesFor(isIncome: income)) {
      for (final keyword in category.keywords) {
        final position = words.indexOf(keyword);
        if (position == -1) {
          continue;
        }
        if (keyword.length > bestLength ||
            (keyword.length == bestLength && position > bestPosition)) {
          categoryId = category.id;
          bestLength = keyword.length;
          bestPosition = position;
        }
      }
    }

    var note = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\s+(?=[,;])'), '')
        .trim();
    note = note.replaceAll(RegExp(r'^[,.;:\-\s]+|[,.;:\-\s]+$'), '').trim();
    if (note.isNotEmpty) {
      note = note[0].toUpperCase() + note.substring(1);
    }

    return ParsedExpense(
      note: note,
      amount: amount,
      isIncome: income,
      categoryId: categoryId,
      date: date,
    );
  }

  /// Các khoản được liệt kê, ngăn bằng dấu phẩy, dấu cộng hoặc "và".
  static bool _isList(String text, List<RegExpMatch> matches) {
    if (_notAddition.hasMatch(text)) {
      return false;
    }
    for (var i = 1; i < matches.length; i++) {
      final between = text.substring(matches[i - 1].end, matches[i].start);
      if (!RegExp(r'[,;+]|\s(?:và|va)\s').hasMatch(between)) {
        return false;
      }
    }
    return true;
  }

  static int? _amountOf(RegExpMatch match) {
    final base = _amountValue(match.group(1)!, match.group(2));
    if (base == null) {
      return null;
    }
    final scale = _scaleOf(match.group(2));
    if (match.group(4) != null) {
      return base + scale ~/ 2;
    }
    final rest = match.group(3);
    if (rest == null) {
      return base;
    }
    // "1tr2" = 1,2 triệu; "1tr25" và "1tr250" = 1,25 triệu; "35k5" = 35,5 nghìn.
    if (scale == 1) {
      return null;
    }
    const divisors = [10, 100, 1000];
    return base + int.parse(rest) * scale ~/ divisors[rest.length - 1];
  }

  static int _scaleOf(String? unit) => switch (unit?.toLowerCase()) {
    'k' || 'nghìn' || 'nghin' || 'ngàn' || 'ngan' => 1000,
    'tr' || 'triệu' || 'trieu' || 'củ' || 'cu' || 'm' => 1000000,
    _ => 1,
  };

  static int? _amountValue(String number, String? unit) {
    final multiplier = _scaleOf(unit);

    // "50.000" hay "1,200,000": dấu phân cách hàng nghìn.
    if (RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(number) && multiplier == 1) {
      return int.parse(number.replaceAll(RegExp('[.,]'), ''));
    }
    final value = double.tryParse(number.replaceAll(',', '.'));
    if (value == null) {
      return null;
    }
    // Số trơn nhỏ như "35" thường là nghìn đồng. Đã ghi rõ "đ" thì giữ nguyên.
    if (unit == null && value < 1000) {
      return (value * 1000).round();
    }
    return (value * multiplier).round();
  }
}
