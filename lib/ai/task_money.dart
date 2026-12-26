import 'dart:math' as math;

import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/vietnamese_text.dart';
import 'category_learner.dart';
import 'personal_memory.dart';
import 'sentence_model.dart';

/// Khoản thu chi app đề nghị ghi khi một việc vừa xong.
class TaskExpense {
  const TaskExpense({
    required this.note,
    required this.amount,
    required this.isIncome,
    required this.categoryId,
    this.pastAmounts = const [],
  });

  final String note;
  final int amount;
  final bool isIncome;
  final String categoryId;

  /// Các lần trước dùng để đoán số tiền, mới nhất trước. Rỗng khi tên việc đã
  /// ghi rõ số tiền.
  final List<int> pastAmounts;
}

/// Nối công việc với thu chi: xong "Đóng tiền điện" thì hỏi ghi khoản chi.
///
/// Số tiền lấy từ tên việc. Tên việc không ghi thì đoán từ các khoản cùng loại
/// người dùng từng ghi; chưa từng ghi thì không hỏi. App không tự ghi gì.
class TaskMoney {
  TaskMoney._();

  /// Cần từng này khoản cùng loại mới dám coi là việc có tốn tiền.
  static const minMatches = 2;

  /// Bỏ qua từng này lần thì thôi hỏi với kiểu việc đó.
  static const maxSkips = 3;
  static const _recentAmounts = 3;

  /// Khoản cũ hơn thế này không còn nói lên thói quen hiện tại.
  static const _lookback = Duration(days: 200);

  /// Từ có mặt ở mọi khoản tiền, không cho biết là khoản gì.
  static const _generic = {
    'đóng', 'trả', 'nộp', 'mua', 'thanh', 'toán', 'chuyển', 'khoản', 'gửi', //
    'tiền', 'hóa', 'hoá', 'đơn', 'tháng', 'kỳ', 'ngày', 'tuần', 'này', 'trước',
    'sau', 'đi', 'cho', 'với', 'và', 'nhớ', 'nhắc', 'cần', 'phải', 'nhận',
    'thu', 'lấy', 'hôm', 'nay', 'qua', 'hàng', 'hằng', 'cuối', 'đầu',
  };
  static final _genericFolded = _generic.map(foldVietnamese).toSet();

  /// Nói về tiền nhưng làm xong thì không có đồng nào ra vào.
  static const _notSpending = [
    'hỏi giá', 'xem giá', 'so sánh', 'khảo giá', 'báo giá', 'ngân sách', //
    'doanh thu', 'doanh số', 'kế hoạch', 'dự toán', 'mục tiêu', 'tiết kiệm',
    'để dành', 'thương lượng', 'đàm phán', 'phân tích', 'đăng bán', 'họp bàn',
    'hủy đơn', 'huỷ đơn', 'hủy vé', 'hủy đặt', 'hủy gói',
  ];

  /// Như trên, nhưng chỉ khi đứng đầu: "In báo cáo 50k" vẫn tốn tiền.
  static const _notSpendingFirst = [
    'báo cáo',
    'viết',
    'tìm',
    'soạn',
    'duyệt',
    'nhắc',
    'kiểm tra',
    'kiểm kho', //
    'khảo sát', 'khiếu nại', 'gọi khách', 'gọi điện', 'gọi cho', 'tính lãi',
    'tính toán', 'xem nhà', 'xem xe', 'xem phòng', 'xem trọ', 'xem đất',
    'nộp báo cáo', 'làm slide',
  ];

  static const _paidVerbs = [
    ..._paying, 'cọc', 'thuê', 'biếu', 'mừng', 'tặng', 'nạp', 'quyên góp', //
    'ủng hộ', 'nhận lương', 'nhận tiền', 'nhận thưởng',
  ];

  /// Mức chắc chắn để tin mạng nơ-ron. Đo ở `task_money_benchmark_test.dart`.
  static const _sureSpending = 0.6;
  static const _sureWork = 0.8;

  /// Tên việc có số tiền nhưng chưa chắc xong việc là tốn tiền ("Đọc hợp đồng 1
  /// tỷ"). Danh sách từ cấm không bao giờ đủ, nên phải thấy dấu hiệu trả tiền.
  static bool _looksPaid(ParsedExpense money, String title) {
    final words = VietnameseWords(title);
    if (money.isReceived || words.containsAny(_paidVerbs)) {
      return true;
    }
    final model = SentenceModel.instance;
    if (model == null) {
      return money.categoryId != null;
    }
    final note = money.note;
    final work = model.probabilities(note, 'task');
    if (work[model.labels['task']!.indexOf('work')] >= _sureWork) {
      return false;
    }
    // "Cà phê với khách", "uống trà sữa": thứ phải mua đứng ngay đầu.
    final startsWithSpending = categoriesFor(isIncome: money.isIncome).any(
      (category) => category.keywords.any(
        (keyword) => const {0, 1}.contains(words.indexOf(keyword)),
      ),
    );
    return startsWithSpending ||
        model.probabilities(note, 'expense').reduce(math.max) >= _sureSpending;
  }

  static bool _isNotSpending(String title) {
    final words = VietnameseWords(title);
    return words.containsAny(_notSpending) ||
        _notSpendingFirst.any((phrase) => words.indexOf(phrase) == 0) ||
        // So đúng dấu, vì "Huy" là tên người.
        const {'hủy', 'huỷ'}.contains(words.words.firstOrNull);
  }

  /// "Học tiếng Anh" không phải lúc đóng "Học phí tiếng Anh": khoản phí chỉ khớp
  /// với việc có nói tới trả tiền.
  static const _paying = [
    'đóng',
    'trả',
    'nộp',
    'mua',
    'thanh toán',
    'tiền',
    'phí',
    'chuyển khoản',
    'gia hạn',
  ];

  /// Các từ cho biết việc hoặc khoản tiền nói về gì: "Đóng tiền điện tháng 12"
  /// và "Tiền điện" đều là {điện}.
  static Set<String> topic(String text) => {
    for (final word in VietnameseWords(text).words)
      if (!word.contains(RegExp(r'\d')) &&
          !_generic.contains(word) &&
          !_genericFolded.contains(word))
        word,
  };

  /// Gõ có dấu thì phải đúng dấu: "chợ" không phải "chờ".
  static bool _sameWord(String a, String b) {
    if (a == b) {
      return true;
    }
    final foldedA = foldVietnamese(a);
    final foldedB = foldVietnamese(b);
    return foldedA == foldedB && (a == foldedA || b == foldedB);
  }

  /// Hơn một nửa số từ là chung. "Mua điện thoại" không phải "tiền điện".
  static bool sameTopic(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) {
      return false;
    }
    final shared = a.where((x) => b.any((y) => _sameWord(x, y))).length;
    return shared / (a.length + b.length - shared) > 0.5;
  }

  static TaskExpense? suggest(
    TaskModel task, {
    required Iterable<ExpenseModel> history,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final title = task.title.trim();
    if (skips(title) >= maxSkips || _isNotSpending(title)) {
      return null;
    }
    final wanted = topic(title);
    final isPaying = VietnameseWords(title).containsAny(_paying);
    final alike = [
      for (final e in history)
        if (current.difference(e.date) < _lookback &&
            sameTopic(wanted, topic(e.note)) &&
            (isPaying || !VietnameseWords(e.note).contains('phí')))
          e,
    ]..sort((a, b) => b.date.compareTo(a.date));

    final parsed = ExpenseTextParser.parse(title, now: current);
    // "Trồng 2000" hay "Phòng 2000" không phải tiền. Số không có đơn vị chỉ được
    // coi là tiền khi tên việc nói tới trả tiền: "Đóng tiền internet 199.000".
    final stated =
        ExpenseTextParser.hasMoneyUnit(title) ||
            (isPaying && ExpenseTextParser.mentionsMoney(title))
        ? parsed.amount
        : null;
    if (stated != null && stated > 0) {
      if (parsed.isTransfer ||
          !_looksPaid(parsed, title) ||
          alike.any(
            (e) => e.amount == stated && _daysBetween(e.date, current) <= 1,
          )) {
        return null;
      }
      return TaskExpense(
        note: parsed.note,
        amount: stated,
        isIncome: parsed.isIncome,
        categoryId: _category(parsed.note, parsed.isIncome, history),
      );
    }

    if (alike.length < minMatches || _alreadyRecorded(alike, current)) {
      return null;
    }
    final latest = alike.first;
    final amounts = [
      for (final e in alike.where((e) => e.isIncome == latest.isIncome))
        e.amount,
    ].take(_recentAmounts).toList();
    return TaskExpense(
      note: title,
      amount: _median(amounts),
      isIncome: latest.isIncome,
      categoryId: latest.categoryId,
      pastAmounts: amounts,
    );
  }

  static String _category(
    String note,
    bool isIncome,
    Iterable<ExpenseModel> history,
  ) =>
      CategoryLearner.guess(note, isIncome: isIncome, history: history) ??
      defaultCategoryId(isIncome: isIncome);

  /// Đã ghi cho kỳ này rồi: khoản gần nhất chưa cách nửa chu kỳ quen thuộc.
  /// Tiền điện mỗi tháng một lần thì khoản ghi tuần trước là của kỳ này.
  static bool _alreadyRecorded(List<ExpenseModel> alike, DateTime now) {
    final gaps = [
      for (var i = 0; i + 1 < alike.length; i++)
        _daysBetween(alike[i + 1].date, alike[i].date),
    ];
    return _daysBetween(alike.first.date, now) * 2 < _median(gaps);
  }

  static int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  static int _median(List<int> values) {
    final sorted = [...values]..sort();
    return sorted[sorted.length ~/ 2];
  }

  // --- Học khi nào nên im lặng ----------------------------------------------

  /// "Đóng tiền điện tháng 11" và "Trả tiền điện" dùng chung một lần đếm.
  static String _memoryKey(String title) {
    final words = topic(title);
    return words.isEmpty ? title : words.join(' ');
  }

  static int skips(String title) =>
      int.tryParse(
        PersonalMemory.correction(
              PersonalMemory.moneyHead,
              _memoryKey(title),
            ) ??
            '',
      ) ??
      0;

  /// Người dùng bấm "Không ghi" thì đếm thêm, ghi thì đếm lại từ đầu.
  static Future<void> answered(String title, {required bool recorded}) =>
      PersonalMemory.learn(
        PersonalMemory.moneyHead,
        _memoryKey(title),
        recorded ? '0' : '${skips(title) + 1}',
        corrected: true,
      );

  /// Những kiểu việc app đã thôi hỏi.
  static List<Lesson> silenced() => [
    for (final lesson in PersonalMemory.lessons(PersonalMemory.moneyHead))
      if ((int.tryParse(lesson.label) ?? 0) >= maxSkips) lesson,
  ];
}
