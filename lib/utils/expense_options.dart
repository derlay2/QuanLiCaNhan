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
      'vé số',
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
    keywords: ['thưởng', 'thuong', 'được cho', 'lì xì', 'quà', 'trúng'],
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
    this.isTransfer = false,
    this.isReceived = false,
    this.isSent = false,
  });

  final String note;
  final int? amount;
  final bool isIncome;
  final String? categoryId;
  final DateTime? date;

  /// Rút tiền chỉ đổi chỗ để tiền, không phải thu hay chi.
  final bool isTransfer;

  /// Câu nói rõ tiền đi về phía mình ("Nam trả mình", "được hoàn"), không chỉ
  /// đoán từ một danh từ như "lương".
  final bool isReceived;

  /// Câu nói rõ mình chuyển tiền cho người khác: "chuyển khoản cho mẹ".
  final bool isSent;
}

/// Phân tích câu nhập nhanh như "cà phê 35k", "lương 15tr", "đổ xăng 1tr2
/// hôm qua" để lấy số tiền, loại thu/chi, danh mục và ngày.
class ExpenseTextParser {
  ExpenseTextParser._();

  static const _start = r'(?<![\p{L}\p{N}])';
  static const _end = r'(?![\p{L}\p{N}])';

  static final _nonIncomeCompounds = RegExp(
    '$_start(?:lương thực|luong thuc|thưởng thức|thuong thuc|tự thưởng|tu thuong)$_end',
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

  /// Xét trước mọi động từ: "mua vé số trúng 5tr" vẫn là tiền vào.
  static const _winning = [
    'số trúng',
    'trúng số',
    'trúng vé số',
    'trúng xổ số',
    'trúng độc đắc',
    'trúng thưởng',
    'trúng giải',
    'nhặt được',
    'được hoàn',
    'được trả lại',
    'được bồi thường',
  ];

  static const _me = ['mình', 'tôi', 'tớ', 'tao'];

  /// "Chuyển khoản cho mẹ". "Mẹ chuyển khoản" hay "chuyển khoản cho mình" thì
  /// không phải.
  static bool _sentByMe(VietnameseWords sentence) {
    var from = 0;
    while (from < sentence.words.length &&
        VietnameseWords(sentence.words[from]).containsAny(_fillers)) {
      from++;
    }
    final words = VietnameseWords(sentence.words.skip(from).join(' '));
    for (final phrase in const [
      'chuyển khoản cho',
      'chuyển tiền cho',
      'chuyển cho',
    ]) {
      if (words.indexOf(phrase) == 0) {
        final to = words.words.skip(phrase.split(' ').length);
        return to.isNotEmpty && !VietnameseWords(to.first).containsAny(_me);
      }
    }
    return false;
  }

  /// "Nam trả mình", "chị Lan chuyển cho mình", "mẹ gửi": tiền đi về phía mình.
  static bool _givenToMe(VietnameseWords sentence) {
    final words = sentence.words;
    bool isOneOf(int index, Iterable<String> expected) =>
        index < words.length &&
        VietnameseWords(words[index]).containsAny(expected);

    for (var i = 0; i < words.length; i++) {
      if (!isOneOf(i, const [
        'trả', 'chuyển', 'gửi', 'đưa', 'cho', 'biếu', 'tặng', 'thưởng', //
      ])) {
        continue;
      }
      final before = VietnameseWords(words.take(i).join(' '));
      final fromGiver = _givers.any((g) => before.indexOf(g) == 0);
      // "Mua áo cho mình", "nấu cơm cho mình" là làm cho mình, không phải tiền
      // vào: trước "cho" phải là một người.
      if (before.containsAny(_paying) ||
          before.contains('gửi') ||
          (isOneOf(i, const ['cho']) && !fromGiver && i != 1) ||
          (i == 0 && !isOneOf(i, const ['trả']))) {
        continue;
      }
      var next = i + 1;
      while (isOneOf(next, const ['lại', 'nợ', 'tiền', 'cho', 'thêm', 'về'])) {
        next++;
      }
      if (isOneOf(next, _me) ||
          (next == words.length && fromGiver && !isOneOf(i, const ['trả']))) {
        return true;
      }
    }
    return false;
  }

  static const _notLent = {'xe', 'sách', 'đồ', 'nhà', 'phòng', 'máy'};

  /// "Vay Nam", "mượn chị Hoa", "xin mẹ", "đòi nợ": tiền về tay mình. "Cho Nam
  /// vay" thì không. So đúng dấu, vì "muon" thường là "muốn", "doi" là "đổi".
  static bool _borrowed(VietnameseWords sentence) {
    final words = sentence.words
        .skipWhile((word) => const {'đi', 'hỏi'}.contains(word))
        .toList();
    if (words.length < 2) {
      return false;
    }
    final next = VietnameseWords(words[1]);
    final fromSomeone = next.containsAny(_givers) || next.contains('tiền');
    return switch (words.first) {
      'vay' => !sentence.contains('trả góp'),
      'mượn' => !next.containsAny(_notLent),
      'muon' || 'xin' => fromSomeone,
      'đòi' => true,
      'doi' => next.contains('nợ'),
      _ => false,
    };
  }

  static const _payVerbs = [
    'trả', 'mua', 'đóng', 'nộp', 'thanh toán', 'chuyển', 'gửi', 'nạp', 'sắm', //
    'đặt',
  ];
  static const _notDone = [
    'chưa', 'không', 'ko', 'khỏi', 'đừng', 'chẳng', 'chả', 'suýt', 'xém', //
    'quên', 'nhịn',
  ];
  static const _notDoneFillers = [
    'kịp', 'có', 'được', 'cần', 'phải', 'muốn', 'dám', 'thèm', 'tiền', 'thì', //
    'nữa',
  ];

  /// Tiền mới nằm trong ý định, chưa ra khỏi túi.
  static const _saving = [
    'để dành', 'tiết kiệm được', 'gom đủ', 'gom được', 'mục tiêu', 'ước gì', //
    'giá mà', 'còn thiếu', 'còn nợ', 'bỏ ống',
  ];

  /// Có các từ này thì "đắt quá" là chê món đã mua.
  static const _bought = [
    'mua', 'trả', 'ăn', 'uống', 'hết', 'mất', 'tốn', 'đóng', 'nộp', 'đổ', //
    'chi', 'tiêu', 'cắt', 'đi', 'vừa', 'đã', 'hôm qua', 'hôm nay', 'tối qua',
    'sáng nay', 'trưa nay', 'chiều nay', 'tối nay',
  ];
  static final _priceRemark = RegExp(
    r'(?:^|\s)(?:đắt|mắc|rẻ|dat qua|mac qua|re qua)'
    r'(?:\s+(?:quá|qua|thế|vậy|ghê|lắm|thật|nhỉ|đấy))*[\s.!]*$',
    caseSensitive: false,
    unicode: true,
  );

  /// "Chưa trả tiền điện 500k", "suýt mua áo 300k", "để dành 5tr", "áo 300k đắt
  /// quá": có số tiền nhưng chưa có đồng nào ra khỏi túi.
  static bool isNotPaidYet(String text) {
    final sentence = VietnameseWords(text);
    final words = sentence.words;
    bool isOneOf(int index, List<String> expected) =>
        index >= 0 &&
        index < words.length &&
        VietnameseWords(words[index]).containsAny(expected);

    var firstPaid = words.length;
    for (var i = 0; i < words.length; i++) {
      final rest = VietnameseWords(words.skip(i).take(2).join(' '));
      if (!_payVerbs.any((verb) => rest.indexOf(verb) == 0)) {
        continue;
      }
      var before = i - 1;
      while (isOneOf(before, _notDoneFillers)) {
        before--;
      }
      // "Suýt quên trả", "đừng quên trả" không có nghĩa là quên trả.
      final forgotNot =
          isOneOf(before, const ['quên']) && isOneOf(before - 1, _notDone);
      if (isOneOf(before, _notDone) &&
          (!forgotNot || isOneOf(before - 1, const ['chưa']))) {
        return true;
      }
      if (firstPaid > i) {
        firstPaid = i;
      }
    }
    final saving = _saving
        .map(sentence.indexOf)
        .where((position) => position != -1);
    if (saving.any((position) => position < firstPaid)) {
      return true;
    }
    return _priceRemark.hasMatch(text) && !sentence.containsAny(_bought);
  }

  /// "rút 1tr", "rút hết 500k".
  static final _bareWithdrawal = RegExp(
    r'^\s*(?:rút|rut)\s+(?:(?:hết|het)\s+)?\d',
    caseSensitive: false,
  );

  static const _withdrawals = [
    'rút tiền',
    'rút atm',
    'rút thẻ',
    'rút tiết kiệm',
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

    if (words.containsAny(_winning) || _givenToMe(words) || _borrowed(words)) {
      return true;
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

  static const _thousand = 'k|nghìn|nghin|ngàn|ngan';

  /// Triệu và tỷ có cùng cách viết phần lẻ: "1tr2", "2 tỷ 5".
  static const _million = 'tr|triệu|trieu|củ|cu|m|tỷ|tỉ|ty';
  static const _dong = 'đ|d|vnd|vnđ';

  /// Phần lẻ viết liền luôn thuộc số tiền ("1tr25", "35k5"). Viết cách ra thì
  /// chỉ nhận khi đứng cuối ý ("3 triệu 2", "80 nghìn 500"), vì "3 triệu 2 tháng" và "35 nghìn
  /// 2 tô" là số lượng.
  static final _amountPattern = RegExp(
    '$_start(?<number>\\d+(?:[.,]\\d+)*)\\s*'
    '(?:(?:(?<thousand>$_thousand)(?:(?<rest1>\\d{1,3})|\\s+(?<rest4>\\d{3})(?=\\s*(?:\$|[,;])))?'
    '|(?<million>$_million)(?:(?<rest2>\\d{1,3})|\\s+(?<rest3>\\d{1,3})(?=\\s*(?:\$|[,;])))?'
    '|(?<dong>$_dong))'
    '(?:\\s+(?<half>rưỡi|ruoi))?)?$_end',
    caseSensitive: false,
    unicode: true,
  );

  /// "35k x 2", "2 x 35k": nhân đơn giá với số lượng.
  static final _timesAfter = RegExp(
    '^\\s*[x×*]\\s*(\\d{1,3})(?![\\d.,]|\\s*(?:$_thousand|$_million|$_dong)$_end)',
    caseSensitive: false,
    unicode: true,
  );
  static final _timesBefore = RegExp(
    r'(?<![\d.,])(\d{1,3})\s*[x×*]\s*$',
    caseSensitive: false,
  );

  static final _discountBefore = RegExp(
    '$_start(?:được\\s+)?(?:giảm|bớt|trừ|thối|khuyến mãi|voucher)(?:\\s+(?:giá|thêm|lại))?\\s*\$',
    caseSensitive: false,
    unicode: true,
  );
  static final _discountPercent = RegExp(
    '$_start(?:giảm|bớt)(?:\\s+giá)?\\s*(\\d{1,2})\\s*%',
    caseSensitive: false,
    unicode: true,
  );
  static final _discountWord = RegExp(
    '$_start(?:giảm|bớt|khuyến mãi|voucher)$_end',
    caseSensitive: false,
    unicode: true,
  );
  static final _totalBefore = RegExp(
    '$_start(?:tổng(?:\\s+cộng)?|tất cả|hết)(?:\\s+là)?\\s*\$',
    caseSensitive: false,
    unicode: true,
  );
  static final _remainingBefore = RegExp(
    '$_start(?:chỉ\\s+)?còn(?:\\s+lại)?\\s*\$',
    caseSensitive: false,
    unicode: true,
  );

  /// Số đứng sau các từ này không phải tiền: "lương tháng 12".
  static final _numberLabelBefore = RegExp(
    '$_start(?:tháng|thang|thứ|thu|năm|nam|lớp|lop|quận|quan|kỳ|ky|số|so)\\s+\$',
    caseSensitive: false,
    unicode: true,
  );

  /// Có các từ này thì hai số tiền không phải để cộng lại: lấy số đầu tiên.
  static final _notAddition = RegExp(
    '$_start(?:cọc|coc|còn|trả trước|tra truoc|nợ|giá gốc|thay vì)$_end',
    caseSensitive: false,
    unicode: true,
  );
  static final _notAdditionBetween = RegExp(
    '$_start(?:được|thành|hoặc|đến|tới)$_end|[-–]',
    caseSensitive: false,
    unicode: true,
  );

  /// Phải thấy rõ là tiền: "35k", "1tr2", "250.000". Số điện thoại, cân nặng hay
  /// số phòng thì không.
  static final _moneyText = RegExp(
    r'(?<![\d\p{L}])(?:\d[\d.,]*\s*(?:k|nghìn|nghin|ngàn|ngan|tr\d*|triệu|trieu|củ|t[ỷỉ]\d*|đ|đồng|dong|vnd)(?![\p{L}])'
    r'|[1-9]\d{0,2}(?:[.,]\d{3})+(?!\d)|[1-9]\d{0,4}000(?!\d))',
    caseSensitive: false,
    unicode: true,
  );

  /// "10k view", "2.000 từ", "chạy 5k": đếm thứ khác, không phải tiền.
  static final _countText = RegExp(
    r'\d[\d.,]*\s*(?:k|nghìn|nghin|ngàn|ngan|triệu|trieu|tr)?\s*'
    r'(?:bước|buoc|từ|chữ|chu|view|views|follow|follows|sub|like|lượt|luot|'
    r'calo|kcal|mét|met|m|km|trang|người|nguoi|sản phẩm|san pham|cây|tờ|câu)'
    r'(?![\p{L}\d])',
    caseSensitive: false,
    unicode: true,
  );
  static final _distance = RegExp(
    r'(?<=^\s*(?:chạy|chay|chạy bộ|chay bo|đi bộ|di bo|đạp xe|dap xe|bơi|boi)\s+)'
    r'\d{1,3}\s*k(?![\p{L}\d])',
    caseSensitive: false,
    unicode: true,
  );
  static final _bareNumber = RegExp(r'\d$');

  static Iterable<String> _moneyIn(String text) => _moneyText
      .allMatches(text.replaceAll(_distance, ' ').replaceAll(_countText, ' '))
      .map((match) => match.group(0)!);

  static bool mentionsMoney(String text) => _moneyIn(text).isNotEmpty;

  /// Có số tiền viết kèm đơn vị ("500k", "2 tỷ"), không chỉ là "199.000".
  static bool hasMoneyUnit(String text) => _moneyIn(text).any(
    (money) =>
        !_bareNumber.hasMatch(money) ||
        money.contains(RegExp(r'\p{L}', unicode: true)),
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

    final money = _readMoney(replaceSpelledMoney(text));
    final amount = money.amount;
    text = money.rest;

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
        // "2 x 80k" sau khi bỏ số tiền còn lại "2 x".
        .replaceFirst(RegExp(r'(?<=\d)\s*[x×*]\s*$'), '')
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
      isTransfer:
          isIncome == null &&
          (words.containsAny(_withdrawals) ||
              _bareWithdrawal.hasMatch(input)) &&
          !words.contains('phí'),
      isReceived:
          income &&
          (words.containsAny(_winning) ||
              _givenToMe(words) ||
              _borrowed(words)),
      isSent: !income && _sentByMe(words),
    );
  }

  /// Tính số tiền của cả câu và phần chữ còn lại để làm ghi chú.
  static ({int? amount, String rest}) _readMoney(String text) {
    // "35kx2" -> "35k x 2".
    final spaced = text.replaceAllMapped(
      RegExp(r'(\d(?:k|tr|đ)?)[x×*](?=\d)', caseSensitive: false),
      (match) => '${match[1]} x ',
    );
    final all = [
      for (final match in _amountPattern.allMatches(spaced))
        if ((_amountOf(match) ?? 0) > 0 &&
            (_unitOf(match) != null ||
                !_numberLabelBefore.hasMatch(spaced.substring(0, match.start))))
          _Money(match, _amountOf(match)!, spaced),
    ];
    // Ưu tiên số có đơn vị tiền ("tháng 9 15tr" -> 15tr), rồi tới số lớn
    // ("35000 x 2"); nếu không có thì lấy số cuối cùng trong câu.
    var items = all.where((m) => _unitOf(m.match) != null).toList();
    if (items.isEmpty) {
      items = all.where((m) => m.times > 1).toList();
    }
    if (items.isEmpty) {
      items = [?all.lastOrNull];
    }
    if (items.isEmpty) {
      return (amount: null, rest: spaced);
    }

    String remove(Iterable<_Money> used) {
      var rest = spaced;
      for (final item in used.toList().reversed) {
        rest = rest.replaceRange(item.start, item.match.end, ' ');
      }
      return rest;
    }

    // "3 cái 50k tổng 150k", "giảm 50k còn 150k": câu đã nói số cuối cùng.
    final isDiscounted = _discountWord.hasMatch(spaced);
    for (final item in items) {
      if (items.length > 1 &&
          (item.isTotal || (isDiscounted && item.isRemaining))) {
        return (amount: item.value, rest: remove([item]));
      }
    }

    final discounts = items.where((m) => m.isDiscount).toList();
    var charges = items.where((m) => !m.isDiscount).toList();
    if (charges.isEmpty) {
      return (amount: items.first.value, rest: remove([items.first]));
    }
    // "Cà phê 35k, bánh mì 20k", "ship 30k đơn 450k": ghi một khoản bằng tổng.
    if (charges.length > 1 && !_isAddition(spaced, charges)) {
      charges = [charges.first];
    }
    final sum = charges.fold(0, (total, m) => total + m.value);
    final off = discounts.fold(0, (total, m) => total + m.value);
    final percent = _discountPercent.firstMatch(spaced);
    final discounted = percent == null
        ? sum - off
        : (sum - off) * (100 - int.parse(percent.group(1)!)) ~/ 100;
    if (discounted <= 0) {
      return (amount: sum, rest: remove(charges));
    }
    return (
      amount: discounted,
      rest: remove(
        [...charges, ...discounts]..sort((a, b) => a.start - b.start),
      ),
    );
  }

  /// "1tr 200k" là một số tiền viết làm hai phần, đơn vị nhỏ dần.
  static bool _isOneAmount(String text, List<_Money> items) {
    for (var i = 1; i < items.length; i++) {
      final before = items[i - 1].match;
      final after = items[i].match;
      if (text.substring(before.end, items[i].start).trim().isNotEmpty ||
          _scaleOf(_unitOf(before)) <= _scaleOf(_unitOf(after)) ||
          _unitOf(after) == null) {
        return false;
      }
    }
    return true;
  }

  static bool _isAddition(String text, List<_Money> items) {
    if (_isOneAmount(text, items)) {
      return true;
    }
    if (_notAddition.hasMatch(text)) {
      return false;
    }
    for (var i = 1; i < items.length; i++) {
      final between = text.substring(items[i - 1].match.end, items[i].start);
      if (_notAdditionBetween.hasMatch(between) ||
          !RegExp(r'[\p{L},;+]', unicode: true).hasMatch(between)) {
        return false;
      }
    }
    return true;
  }

  static String? _unitOf(RegExpMatch match) =>
      match.namedGroup('thousand') ??
      match.namedGroup('million') ??
      match.namedGroup('dong');

  static int? _amountOf(RegExpMatch match) {
    final unit = _unitOf(match);
    final base = _amountValue(match.namedGroup('number')!, unit);
    if (base == null) {
      return null;
    }
    final scale = _scaleOf(unit);
    if (match.namedGroup('half') != null) {
      return base + scale ~/ 2;
    }
    final rest =
        match.namedGroup('rest1') ??
        match.namedGroup('rest2') ??
        match.namedGroup('rest3') ??
        match.namedGroup('rest4');
    if (rest == null) {
      return base;
    }
    // "1tr2" = 1,2 triệu; "1tr25" và "1tr250" = 1,25 triệu; "35k5" = 35,5 nghìn.
    const divisors = [10, 100, 1000];
    return base + int.parse(rest) * scale ~/ divisors[rest.length - 1];
  }

  static int _scaleOf(String? unit) => switch (unit?.toLowerCase()) {
    'k' || 'nghìn' || 'nghin' || 'ngàn' || 'ngan' => 1000,
    'tr' || 'triệu' || 'trieu' || 'củ' || 'cu' || 'm' => 1000000,
    'tỷ' || 'tỉ' || 'ty' => 1000000000,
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

/// Một số tiền trong câu, đã nhân với số lượng viết cạnh nó.
class _Money {
  _Money(this.match, int unitPrice, String text)
    : times = _timesOf(match, text),
      isDiscount = ExpenseTextParser._discountBefore.hasMatch(
        text.substring(0, match.start),
      ),
      isTotal = ExpenseTextParser._totalBefore.hasMatch(
        text.substring(0, match.start),
      ),
      isRemaining = ExpenseTextParser._remainingBefore.hasMatch(
        text.substring(0, match.start),
      ),
      start = _startOf(match, text) {
    value = unitPrice * times;
  }

  final RegExpMatch match;
  final int times;
  final bool isDiscount;
  final bool isTotal;
  final bool isRemaining;

  /// Vị trí bắt đầu, gồm cả chữ "giảm", "tổng" đứng ngay trước.
  final int start;
  late final int value;

  static int _timesOf(RegExpMatch match, String text) {
    final count =
        ExpenseTextParser._timesAfter
            .firstMatch(text.substring(match.end))
            ?.group(1) ??
        ExpenseTextParser._timesBefore
            .firstMatch(text.substring(0, match.start))
            ?.group(1);
    final times = int.tryParse(count ?? '') ?? 1;
    // "2 x 3" không có đơn vị không phải là tiền.
    final isMoney =
        ExpenseTextParser._unitOf(match) != null ||
        match.namedGroup('number')!.length >= 4;
    return isMoney && times > 0 ? times : 1;
  }

  static int _startOf(RegExpMatch match, String text) {
    final before = text.substring(0, match.start);
    final word =
        ExpenseTextParser._discountBefore.firstMatch(before) ??
        ExpenseTextParser._totalBefore.firstMatch(before);
    return word?.start ?? match.start;
  }
}
