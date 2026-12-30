import '../models/expense_model.dart';
import '../utils/expense_options.dart';
import '../utils/vietnamese_text.dart';
import 'context_selector.dart';
import 'health_coach.dart';
import 'life_data.dart';
import 'task_advisor.dart';
import 'task_assistant.dart';
import 'task_search.dart';

export 'life_data.dart';

/// Trợ lý hỏi đáp tổng hợp: công việc, chi tiêu và sức khỏe.
///
/// Câu hỏi về chi tiêu và sức khỏe được trả lời bằng số liệu tính trên máy.
/// Câu hỏi về công việc chuyển cho [TaskAssistant]. Câu không khớp trả về `null`
/// để chuyển cho model.
class LifeAssistant {
  LifeAssistant._();

  /// Cụm từ cho biết câu hỏi về tiền. Không dùng riêng chữ "chi" hay "tiêu" vì
  /// chúng nằm trong "chi Lan" (gõ không dấu), "mục tiêu".
  static const _financePhrases = [
    'chi tiêu',
    'thu nhập',
    'ngân sách',
    'đã chi',
    'chi bao nhiêu',
    'chi hết',
    'chi nhiều',
    'chi ít',
    'chi hơn',
    'chi gì',
    'chi cho',
    'tôi chi',
    'mình chi',
    'tổng chi',
    'khoản chi',
    'đã tiêu',
    'tiêu bao nhiêu',
    'tiêu hết',
    'tiêu nhiều',
    'tiêu ít',
    'tiêu gì',
    'tôi tiêu',
    'mình tiêu',
    'tiêu tiền',
  ];
  static const _healthPhrases = [
    'bmi',
    'chỉ số cơ thể',
    'lịch tập',
    'tập gì',
    'buổi tập',
    'tập luyện',
    'tập thể dục',
    'tập gym',
    'tôi tập',
    'mình tập',
    'nên tập',
  ];

  /// Câu có giờ cụ thể ("tập gym 17h") là đặt lịch, không phải hỏi lịch tập.
  static final _clock = RegExp(r'\d\s*(?:h|g|gio|:)');

  static bool isFinanceQuestion(String question) =>
      VietnameseWords(question).containsAny(_financePhrases);

  static String? answerDirectly(String question, LifeData data) {
    final found = TaskSearch.answer(question, data.tasks, now: data.now);
    if (found != null) {
      return found;
    }
    final words = VietnameseWords(question);
    final folded = foldVietnamese(question);
    if (words.containsAny(_financePhrases)) {
      return _finance(words, folded, data);
    }
    if (words.containsAny(_healthPhrases) && !_clock.hasMatch(folded)) {
      return _health(words, data);
    }
    return TaskAssistant.answerDirectly(question, data.tasks, now: data.now);
  }

  /// Ngữ cảnh gửi cho model, chỉ gồm phần liên quan đến [question]:
  /// việc khớp câu hỏi, chi tiêu khi hỏi về tiền, sức khỏe khi hỏi về tập luyện.
  static String contextFor(LifeData data, String question) {
    final parts = <String>[];

    final tasks = ContextSelector.relevantTasks(
      question,
      data.tasks,
      now: data.now,
    );
    // Số lượng do code đếm: LlmGuard chặn mọi con số không có trong ngữ cảnh.
    final open = data.tasks.where((task) => !task.isCompleted).length;
    parts.add('Tổng số việc chưa xong: $open.');
    parts.add(
      tasks.isEmpty
          ? 'Công việc: không có việc nào đang chờ liên quan.'
          : 'Công việc liên quan (${tasks.length} việc):\n'
                '${TaskAdvisor.describe(tasks)}',
    );

    if (ContextSelector.wantsFinance(question)) {
      parts.add(financeContext(data));
    }

    if (ContextSelector.wantsHealth(question)) {
      parts.add(healthContext(data));
    }
    return parts.join('\n');
  }

  /// Số liệu chi tiêu đã tính sẵn bằng code, để model không phải tự tính.
  static String financeContext(LifeData data) {
    final stats = LifeStats.compute(data);
    final month = _inMonth(data.expenses, data.now);
    final income = _sum(month.where((e) => e.isIncome));
    final todaySpent = _sum(
      month.where((e) => !e.isIncome && _sameDay(e.date, data.now)),
    );
    final lines = <String>[
      'Chi tiêu tháng này: ${formatMoney(stats.monthSpent)}.',
      'Chi tiêu tháng trước: ${formatMoney(stats.lastMonthSpent)}.',
      'Thu nhập tháng này: ${formatMoney(income)}.',
      'Chi hôm nay: ${formatMoney(todaySpent)}.',
    ];
    if (data.monthlyBudget > 0) {
      final remaining = data.monthlyBudget - stats.monthSpent;
      lines.add(
        'Ngân sách tháng: ${formatMoney(data.monthlyBudget)}, '
        '${remaining >= 0 ? 'còn lại ${formatMoney(remaining)}' : 'vượt ${formatMoney(-remaining)}'}.',
      );
    } else {
      lines.add('Chưa đặt ngân sách tháng.');
    }
    final top = _topCategories(month, count: 3);
    if (top.isNotEmpty) {
      lines.add(
        'Chi nhiều nhất: ${top.map((c) => '${c.label} ${formatMoney(c.amount)}').join(', ')}.',
      );
    }
    return lines.join('\n');
  }

  /// Số liệu sức khỏe đã tính sẵn: BMI, số buổi tập tuần này và lịch hôm nay.
  static String healthContext(LifeData data) {
    final profile = data.profile;
    if (profile == null) {
      return 'Sức khỏe: chưa có hồ sơ.';
    }
    final plan = HealthCoach.createPlan(profile);
    final stats = LifeStats.compute(data);
    final lines = <String>['Sức khỏe: ${plan.title}. ${plan.summary}'];
    if (stats.bmiLabel != null) {
      lines.add(
        'BMI tham khảo: ${profile.bmi.toStringAsFixed(1)} (${stats.bmiLabel}).',
      );
    } else {
      lines.add('BMI không áp dụng cho người dưới 18 tuổi.');
    }
    lines.add(
      'Buổi tập tuần này: ${stats.workoutsThisWeek}/${stats.workoutsPlanned}.',
    );
    final today = plan.days[data.now.weekday - 1];
    lines.add(
      today.isRest
          ? 'Hôm nay: ngày nghỉ theo lịch tập.'
          : 'Hôm nay: ${today.activity} (${profile.sessionMinutes} phút).',
    );
    return lines.join('\n');
  }

  static String promptFor(String question, LifeData data) {
    return 'Dữ liệu của người dùng:\n${contextFor(data, question)}\n\n'
        'Câu hỏi: $question\n'
        'Chỉ trả lời dựa trên dữ liệu trên. Nếu dữ liệu không có thông tin đó, '
        'hãy nói rõ là không có.';
  }

  // --- Chi tiêu -------------------------------------------------------------

  static String _finance(VietnameseWords words, String folded, LifeData data) {
    final now = data.now;
    final comparison = _compare(words, folded, data);
    if (comparison != null) {
      return comparison;
    }
    final period = _periodOf(words, folded, now);
    if (period == null) {
      return 'Mình chỉ tính được chi tiêu theo ngày, tuần, tháng hoặc năm. '
          'Ví dụ: "tuần trước tôi chi bao nhiêu?".';
    }
    final items = data.expenses
        .where(
          (e) => !e.date.isBefore(period.from) && e.date.isBefore(period.to),
        )
        .toList();
    final isThisMonth =
        period.from == DateTime(now.year, now.month) &&
        period.to == DateTime(now.year, now.month + 1);

    if (words.contains('thu nhập')) {
      final income = _sum(items.where((e) => e.isIncome));
      return '${period.label} ghi nhận thu nhập ${formatMoney(income)}.';
    }

    if (isThisMonth && words.containsAny(const ['ngân sách', 'còn lại'])) {
      if (data.monthlyBudget <= 0) {
        return 'Bạn chưa đặt ngân sách tháng. Đặt trong Cài đặt hoặc mục Chi tiêu.';
      }
      final spent = _sum(items.where((e) => !e.isIncome));
      final remaining = data.monthlyBudget - spent;
      return remaining >= 0
          ? 'Ngân sách ${formatMoney(data.monthlyBudget)}, đã chi '
                '${formatMoney(spent)}, còn lại ${formatMoney(remaining)}.'
          : 'Ngân sách ${formatMoney(data.monthlyBudget)}, đã chi '
                '${formatMoney(spent)}, vượt ${formatMoney(-remaining)}.';
    }

    final category = categoriesFor(
      isIncome: false,
    ).where((c) => words.contains(c.label.toLowerCase())).firstOrNull;
    final spent = _sum(
      items.where(
        (e) => !e.isIncome && (category == null || e.categoryId == category.id),
      ),
    );
    final forCategory = category == null ? '' : ' cho ${category.label}';
    if (spent == 0) {
      final none = period.to.isAfter(now) ? 'chưa có' : 'không có';
      return '${period.label} $none khoản chi nào$forCategory.';
    }
    final buffer = StringBuffer(
      '${period.label} bạn đã chi ${formatMoney(spent)}$forCategory.',
    );
    final isOneDay = period.to.difference(period.from).inHours <= 25;
    if (category == null && !isOneDay) {
      final top = _topCategory(items);
      buffer.write(' Nhiều nhất là ${top.label} (${formatMoney(top.amount)}).');
    }
    if (isThisMonth && category == null && data.monthlyBudget > 0) {
      final remaining = data.monthlyBudget - spent;
      buffer.write(
        remaining >= 0
            ? ' Còn lại ${formatMoney(remaining)} trong ngân sách.'
            : ' Đã vượt ngân sách ${formatMoney(-remaining)}.',
      );
    }
    return buffer.toString();
  }

  /// Kỳ đứng trước nó, dùng khi câu chỉ nói một kỳ: "tháng này chi nhiều hơn?".
  static const _previousPeriod = {
    'hôm nay': 'hôm qua',
    'tuần này': 'tuần trước',
    'tháng này': 'tháng trước',
    'năm nay': 'năm ngoái',
  };
  static const _comparablePeriods = [
    'hôm nay',
    'hôm qua',
    'hôm kia',
    'tuần này',
    'tuần trước',
    'tháng này',
    'tháng trước',
    'năm nay',
    'năm ngoái',
    'năm trước',
  ];

  /// "Tháng này chi nhiều hơn tháng trước không?". `null` khi không so sánh.
  static String? _compare(VietnameseWords words, String folded, LifeData data) {
    if (!words.containsAny(const ['hơn', 'so với', 'bằng']) ||
        RegExp(r'\bhon \d').hasMatch(folded)) {
      return null;
    }
    final named = <(int, String)>[
      for (final phrase in _comparablePeriods)
        if (words.contains(phrase)) (words.indexOf(phrase), phrase),
      for (final match in RegExp(
        r'thang \d{1,2}(?:(?:/| nam )\d{4})?(?!\d)',
      ).allMatches(folded))
        (' '.allMatches(folded.substring(0, match.start)).length, match[0]!),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final phrases = [for (final item in named) item.$2];
    if (phrases.length == 1 && _previousPeriod[phrases.single] != null) {
      phrases.add(_previousPeriod[phrases.single]!);
    }
    if (phrases.length != 2) {
      return null;
    }
    final periods = [
      for (final phrase in phrases)
        ?_periodOf(VietnameseWords(phrase), foldVietnamese(phrase), data.now),
    ];
    if (periods.length != 2) {
      return null;
    }

    final isIncome = words.contains('thu nhập');
    final category = isIncome
        ? null
        : categoriesFor(
            isIncome: false,
          ).where((c) => words.contains(c.label.toLowerCase())).firstOrNull;
    final amounts = [
      for (final period in periods)
        _sum(
          data.expenses.where(
            (e) =>
                e.isIncome == isIncome &&
                (category == null || e.categoryId == category.id) &&
                !e.date.isBefore(period.from) &&
                e.date.isBefore(period.to),
          ),
        ),
    ];
    final verb = isIncome ? 'thu' : 'chi';
    final forCategory = category == null ? '' : ' cho ${category.label}';
    final difference = amounts[0] - amounts[1];
    final second = periods[1].label;
    final result = difference == 0
        ? 'hai kỳ bằng nhau'
        : '${difference > 0 ? 'nhiều' : 'ít'} hơn '
              '${formatMoney(difference.abs())}';
    // So một kỳ mới đi được một phần với cả kỳ trước thì phải nói rõ.
    final ongoing = periods.where((p) => p.to.isAfter(data.now)).firstOrNull;
    final note = ongoing == null
        ? ''
        : ' ${ongoing.label} chưa hết nên con số còn thay đổi.';
    return '${periods[0].label} $verb ${formatMoney(amounts[0])}$forCategory, '
        '${second[0].toLowerCase()}${second.substring(1)} $verb '
        '${formatMoney(amounts[1])}: $result.$note';
  }

  /// Các cách nói thời gian chưa tính được. Phải nói rõ, không trả lời thay
  /// bằng số của tháng này.
  static const _unsupportedPeriods = [
    'quý',
    'cuối tuần',
    'đầu tháng',
    'cuối tháng',
    'sáng nay',
    'chiều nay',
    'tối nay',
    'ngày mai',
    'tuần sau',
    'tháng sau',
    'năm sau',
  ];

  /// Kỳ được hỏi: từ [from] tới trước [to]. Không nói kỳ thì là tháng này.
  /// `null` khi câu có nói kỳ nhưng chưa hỗ trợ.
  static ({String label, DateTime from, DateTime to})? _periodOf(
    VietnameseWords words,
    String folded,
    DateTime now,
  ) {
    DateTime day(int offset) => DateTime(now.year, now.month, now.day + offset);
    if (words.containsAny(_unsupportedPeriods) ||
        RegExp(
          r'(?:^|\s)tu\s+(?:ngay|thang|dau|\d).*\sden\s',
        ).hasMatch(folded)) {
      return null;
    }

    if (words.contains('hôm qua')) {
      return (label: 'Hôm qua', from: day(-1), to: day(0));
    }
    if (words.contains('hôm kia')) {
      return (label: 'Hôm kia', from: day(-2), to: day(-1));
    }
    if (words.contains('hôm nay')) {
      return (label: 'Hôm nay', from: day(0), to: day(1));
    }

    final lastDays = RegExp(
      r'(\d{1,3}) ngay (?:qua|gan day|vua qua|truoc)',
    ).firstMatch(folded);
    if (lastDays != null) {
      final count = int.parse(lastDays.group(1)!);
      return count == 0
          ? null
          : (label: '$count ngày qua', from: day(1 - count), to: day(1));
    }

    final monday = 1 - now.weekday;
    if (words.containsAny(const ['tuần trước', 'tuần qua', 'tuần rồi'])) {
      return (label: 'Tuần trước', from: day(monday - 7), to: day(monday));
    }
    if (words.contains('tuần này')) {
      return (label: 'Tuần này', from: day(monday), to: day(monday + 7));
    }

    if (words.containsAny(const ['tháng trước', 'tháng rồi', 'tháng qua'])) {
      return (
        label: 'Tháng trước',
        from: DateTime(now.year, now.month - 1),
        to: DateTime(now.year, now.month),
      );
    }
    if (words.containsAny(const ['năm ngoái', 'năm trước', 'năm rồi'])) {
      return (
        label: 'Năm ngoái',
        from: DateTime(now.year - 1),
        to: DateTime(now.year),
      );
    }
    if (words.contains('năm nay')) {
      return (
        label: 'Năm nay',
        from: DateTime(now.year),
        to: DateTime(now.year + 1),
      );
    }

    final date = RegExp(
      r'(?<!\d)(\d{1,2})(?:/| thang )(\d{1,2})(?:(?:/| nam )(\d{4}))?(?!\d)',
    ).firstMatch(folded);
    if (date != null) {
      final month = int.parse(date.group(2)!);
      final dayOfMonth = int.parse(date.group(1)!);
      var year = int.tryParse(date.group(3) ?? '') ?? now.year;
      if (date.group(3) == null &&
          DateTime(year, month, dayOfMonth).isAfter(now)) {
        year--;
      }
      final from = DateTime(year, month, dayOfMonth);
      return from.month != month || from.day != dayOfMonth
          ? null
          : (
              label: 'Ngày $dayOfMonth/$month/$year',
              from: from,
              to: DateTime(year, month, dayOfMonth + 1),
            );
    }

    final month = RegExp(
      r'thang (\d{1,2})(?:(?:/| nam )(\d{4}))?(?!\d)',
    ).firstMatch(folded);
    if (month != null) {
      final number = int.parse(month.group(1)!);
      if (number < 1 || number > 12) {
        return null;
      }
      final year =
          int.tryParse(month.group(2) ?? '') ??
          (number > now.month ? now.year - 1 : now.year);
      return (
        label: 'Tháng $number/$year',
        from: DateTime(year, number),
        to: DateTime(year, number + 1),
      );
    }
    if (RegExp(r'(?:^|\s)ngay \d').hasMatch(folded)) {
      return null;
    }

    return (
      label: 'Tháng này',
      from: DateTime(now.year, now.month),
      to: DateTime(now.year, now.month + 1),
    );
  }

  static List<({String label, int amount})> _topCategories(
    List<ExpenseModel> items, {
    required int count,
  }) {
    final totals = <String, int>{};
    for (final expense in items.where((e) => !e.isIncome)) {
      totals[expense.categoryId] =
          (totals[expense.categoryId] ?? 0) + expense.amount;
    }
    final sorted = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final entry in sorted.take(count))
        (label: expenseCategoryFor(entry.key).label, amount: entry.value),
    ];
  }

  static List<ExpenseModel> _inMonth(List<ExpenseModel> items, DateTime now) =>
      items
          .where((e) => e.date.year == now.year && e.date.month == now.month)
          .toList();

  static int _sum(Iterable<ExpenseModel> items) =>
      items.fold(0, (total, e) => total + e.amount);

  static ({String label, int amount}) _topCategory(List<ExpenseModel> items) {
    final totals = <String, int>{};
    for (final expense in items.where((e) => !e.isIncome)) {
      totals[expense.categoryId] =
          (totals[expense.categoryId] ?? 0) + expense.amount;
    }
    final top = totals.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return (label: expenseCategoryFor(top.key).label, amount: top.value);
  }

  // --- Sức khỏe -------------------------------------------------------------

  static String _health(VietnameseWords words, LifeData data) {
    final profile = data.profile;
    if (profile == null) {
      return 'Bạn chưa có hồ sơ sức khỏe. Vào mục Sức khỏe để nhập chiều cao, '
          'cân nặng và tuổi.';
    }
    final plan = HealthCoach.createPlan(profile);

    if (words.containsAny(const ['bmi', 'chỉ số cơ thể'])) {
      final label = plan.bmiLabel;
      if (label == null) {
        return 'BMI không dùng để đánh giá người dưới 18 tuổi. '
            'Hãy trao đổi với phụ huynh hoặc người hướng dẫn.';
      }
      return 'BMI tham khảo của bạn là ${profile.bmi.toStringAsFixed(1)}: '
          '$label. Đây chỉ là chỉ số tham khảo.';
    }

    if (words.contains('hôm nay')) {
      final today = plan.days[data.now.weekday - 1];
      return today.isRest
          ? 'Hôm nay là ngày nghỉ theo lịch tập.'
          : 'Hôm nay: ${today.activity} (${profile.sessionMinutes} phút).';
    }

    return '${plan.title}. ${plan.summary}';
  }

  // --- Tiện ích -------------------------------------------------------------

  static bool _sameDay(DateTime value, DateTime day) =>
      value.year == day.year &&
      value.month == day.month &&
      value.day == day.day;
}
