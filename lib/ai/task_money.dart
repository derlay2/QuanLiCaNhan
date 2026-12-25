import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/vietnamese_text.dart';
import 'category_learner.dart';
import 'personal_memory.dart';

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

  /// Mới hỏi giá, chưa mua.
  static const _notSpending = [
    'hỏi giá',
    'xem giá',
    'so sánh',
    'khảo giá',
    'lập ngân sách',
    'báo giá',
  ];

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
    if (skips(title) >= maxSkips ||
        VietnameseWords(title).containsAny(_notSpending)) {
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
    final stated = ExpenseTextParser.mentionsMoney(title)
        ? parsed.amount
        : null;
    if (stated != null && stated > 0) {
      if (parsed.isTransfer ||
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
