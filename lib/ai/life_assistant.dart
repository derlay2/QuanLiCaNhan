import '../models/expense_model.dart';
import '../utils/expense_options.dart';
import '../utils/vietnamese_text.dart';
import 'context_selector.dart';
import 'health_coach.dart';
import 'life_data.dart';
import 'task_advisor.dart';
import 'task_assistant.dart';

export 'life_data.dart';

/// Trợ lý hỏi đáp tổng hợp: công việc, chi tiêu và sức khỏe.
///
/// Câu hỏi về chi tiêu và sức khỏe được trả lời bằng số liệu tính trên máy.
/// Câu hỏi về công việc chuyển cho [TaskAssistant]. Câu không khớp trả về `null`
/// để chuyển cho model.
class LifeAssistant {
  LifeAssistant._();

  static String? answerDirectly(String question, LifeData data) {
    final text = ' ${foldVietnamese(question)} ';

    if (_hasAny(text, const [
      ' chi ',
      ' tieu ',
      ' da chi ',
      ' thu nhap ',
      ' ngan sach ',
    ])) {
      final answer = _finance(text, data);
      if (answer != null) {
        return answer;
      }
    }

    if (_hasAny(text, const [
      ' bmi ',
      ' chi so co the ',
      ' tap ',
      ' lich tap ',
      ' tap gi ',
    ])) {
      final answer = _health(text, data);
      if (answer != null) {
        return answer;
      }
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
    parts.add(
      tasks.isEmpty
          ? 'Công việc: không có việc nào đang chờ liên quan.'
          : 'Công việc liên quan:\n${TaskAdvisor.describe(tasks)}',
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

  static String? _finance(String text, LifeData data) {
    final now = data.now;
    final monthExpenses = _inMonth(data.expenses, now);

    if (_hasAny(text, const [' thu nhap '])) {
      final income = _sum(monthExpenses.where((e) => e.isIncome));
      return 'Tháng này ghi nhận thu nhập ${formatMoney(income)}.';
    }

    if (_hasAny(text, const [' ngan sach ', ' con lai '])) {
      if (data.monthlyBudget <= 0) {
        return 'Bạn chưa đặt ngân sách tháng. Đặt trong Cài đặt hoặc mục Chi tiêu.';
      }
      final spent = _sum(monthExpenses.where((e) => !e.isIncome));
      final remaining = data.monthlyBudget - spent;
      return remaining >= 0
          ? 'Ngân sách ${formatMoney(data.monthlyBudget)}, đã chi '
                '${formatMoney(spent)}, còn lại ${formatMoney(remaining)}.'
          : 'Ngân sách ${formatMoney(data.monthlyBudget)}, đã chi '
                '${formatMoney(spent)}, vượt ${formatMoney(-remaining)}.';
    }

    if (_hasAny(text, const [' hom nay '])) {
      final today = monthExpenses.where(
        (e) => !e.isIncome && _sameDay(e.date, now),
      );
      final spent = _sum(today);
      return spent == 0
          ? 'Hôm nay chưa có khoản chi nào.'
          : 'Hôm nay bạn đã chi ${formatMoney(spent)}.';
    }

    final spent = _sum(monthExpenses.where((e) => !e.isIncome));
    if (spent == 0) {
      return 'Tháng này chưa có khoản chi nào.';
    }
    final top = _topCategory(monthExpenses);
    final buffer = StringBuffer(
      'Tháng này bạn đã chi ${formatMoney(spent)}. '
      'Nhiều nhất là ${top.label} (${formatMoney(top.amount)}).',
    );
    if (data.monthlyBudget > 0) {
      final remaining = data.monthlyBudget - spent;
      buffer.write(
        remaining >= 0
            ? ' Còn lại ${formatMoney(remaining)} trong ngân sách.'
            : ' Đã vượt ngân sách ${formatMoney(-remaining)}.',
      );
    }
    return buffer.toString();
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

  static String? _health(String text, LifeData data) {
    final profile = data.profile;
    if (profile == null) {
      return 'Bạn chưa có hồ sơ sức khỏe. Vào mục Sức khỏe để nhập chiều cao, '
          'cân nặng và tuổi.';
    }
    final plan = HealthCoach.createPlan(profile);

    if (_hasAny(text, const [' bmi ', ' chi so co the '])) {
      final label = plan.bmiLabel;
      if (label == null) {
        return 'BMI không dùng để đánh giá người dưới 18 tuổi. '
            'Hãy trao đổi với phụ huynh hoặc người hướng dẫn.';
      }
      return 'BMI tham khảo của bạn là ${profile.bmi.toStringAsFixed(1)}: '
          '$label. Đây chỉ là chỉ số tham khảo.';
    }

    if (_hasAny(text, const [' hom nay '])) {
      final today = plan.days[data.now.weekday - 1];
      return today.isRest
          ? 'Hôm nay là ngày nghỉ theo lịch tập.'
          : 'Hôm nay: ${today.activity} (${profile.sessionMinutes} phút).';
    }

    return '${plan.title}. ${plan.summary}';
  }

  // --- Tiện ích -------------------------------------------------------------

  static bool _hasAny(String text, List<String> phrases) =>
      phrases.any(text.contains);

  static bool _sameDay(DateTime value, DateTime day) =>
      value.year == day.year &&
      value.month == day.month &&
      value.day == day.day;
}
