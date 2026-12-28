import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/category_learner.dart';
import '../ai/habit_engine.dart';
import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../models/expense_model.dart';
import '../services/settings_service.dart';
import '../services/undo.dart';
import '../theme/app_theme.dart';
import '../utils/expense_options.dart';
import '../widgets/hide_on_keyboard.dart';
import '../widgets/hold_to_talk_button.dart';
import '../widgets/suggestion_panel.dart';
import '../widgets/undo_bar.dart';
import 'add_expense_screen.dart';

/// Quản lý chi tiêu: tổng kết theo tháng, ngân sách, chi theo danh mục và
/// danh sách các khoản thu chi.
class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  final _quickController = TextEditingController();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<ExpenseModel> _items = [];

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  @override
  void initState() {
    super.initState();
    ExpenseDb.changes.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    ExpenseDb.changes.removeListener(_reload);
    _quickController.dispose();
    super.dispose();
  }

  void _reload() {
    if (!mounted) {
      return;
    }
    setState(() => _items = ExpenseDb.inMonth(_month));
  }

  void _changeMonth(int delta) {
    _month = DateTime(_month.year, _month.month + delta);
    _reload();
  }

  int get _totalExpense =>
      _items.where((e) => !e.isIncome).fold(0, (sum, e) => sum + e.amount);

  int get _totalIncome =>
      _items.where((e) => e.isIncome).fold(0, (sum, e) => sum + e.amount);

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Cảnh báo khi khoản chi vừa thêm làm chạm 80% hoặc vượt ngân sách.
  String? _budgetWarning(int before) {
    final budget = SettingsService.monthlyBudget;
    if (budget <= 0 || !_isCurrentMonth) {
      return null;
    }
    final after = _totalExpense;
    if (before <= budget && after > budget) {
      return 'Bạn đã vượt ngân sách tháng ${formatMoney(after - budget)}!';
    }
    if (before < budget * 0.8 && after >= budget * 0.8) {
      return 'Bạn đã dùng hơn 80% ngân sách tháng này.';
    }
    return null;
  }

  /// Người dùng tự chọn thu hoặc chi cho câu đang nhập; `null` là để app đoán.
  bool? _quickIsIncome;

  /// Cho thấy app hiểu câu nhập thế nào, và cho đổi thu/chi trước khi ghi.
  Widget _buildQuickPreview() {
    final parsed = ExpenseTextParser.parse(
      _quickController.text,
      isIncome: _quickIsIncome,
    );
    final amount = parsed.amount;
    if (amount == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          for (final isIncome in const [false, true]) ...[
            ChoiceChip(
              label: Text(isIncome ? 'Thu' : 'Chi'),
              selected: !parsed.isTransfer && parsed.isIncome == isIncome,
              onSelected: (_) => setState(() => _quickIsIncome = isIncome),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              formatMoney(amount),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _quickAdd() async {
    final text = _quickController.text.trim();
    if (text.isEmpty) {
      return;
    }
    final parsed = ExpenseTextParser.parse(text, isIncome: _quickIsIncome);
    if (parsed.amount == null) {
      _showMessage('Không thấy số tiền. Thử "cà phê 35k" hoặc "lương 15tr".');
      return;
    }

    if (parsed.isTransfer) {
      _showMessage(
        'Rút tiền chỉ là chuyển sang tiền mặt nên chưa ghi. Nếu vẫn muốn ghi, '
        'hãy chọn Chi rồi thêm lại.',
      );
      return;
    }

    final before = _totalExpense;
    final now = DateTime.now();
    final expense = await ExpenseDb.add(
      amount: parsed.amount!,
      isIncome: parsed.isIncome,
      categoryId:
          CategoryLearner.guess(
            parsed.note,
            isIncome: parsed.isIncome,
            history: ExpenseDb.getAll(),
          ) ??
          defaultCategoryId(isIncome: parsed.isIncome),
      date: parsed.date ?? now,
      note: parsed.note,
    );
    _quickController.clear();
    _quickIsIncome = null;
    if (!mounted) {
      return;
    }
    if (!_isCurrentMonth) {
      _month = DateTime(now.year, now.month);
      _reload();
    }
    final category = expenseCategoryFor(expense.categoryId);
    // Gộp vào một câu: thông báo thứ hai sẽ đẩy mất nút hoàn tác.
    final warning = expense.isIncome ? null : _budgetWarning(before);
    showUndo(
      ScaffoldMessenger.of(context),
      [
        'Đã ghi ${expense.isIncome ? 'thu' : 'chi'} '
            '${formatMoney(expense.amount)} · ${category.label}',
        ?warning,
      ].join('\n'),
      Undo.addedExpense(expense.id),
    );
  }

  Future<void> _openEditor([ExpenseModel? expense]) async {
    final before = _totalExpense;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddExpenseScreen(
          expense: expense,
          initialDate: _isCurrentMonth ? null : _month,
        ),
      ),
    );
    if (saved == true && mounted && expense == null) {
      final warning = _budgetWarning(before);
      if (warning != null) {
        _showMessage(warning);
      }
    }
  }

  /// Hỏi xác nhận trước khi xóa khoản chi bằng cách vuốt.
  Future<bool> _confirmDelete(ExpenseModel expense) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa khoản chi?'),
        content: Text('Xóa khoản ${formatMoney(expense.amount)} này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _delete(ExpenseModel expense) async {
    final deleted = expense.copy();
    // Gỡ khỏi danh sách ngay để Dismissible đã vuốt không còn trong cây widget.
    setState(() => _items.removeWhere((e) => e.id == expense.id));
    await ExpenseDb.delete(expense.id);
    if (!mounted) {
      return;
    }
    showUndo(
      ScaffoldMessenger.of(context),
      'Đã xóa ${formatMoney(deleted.amount)}',
      Undo(() => ExpenseDb.restore(deleted)),
    );
  }

  Future<void> _editBudget() async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) => const _BudgetDialog(),
    );
    if (result != null) {
      await SettingsService.setMonthlyBudget(result);
      // Báo cho cả thẻ "Hôm nay" ở trang chính.
      ExpenseDb.notifyExternalChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.pageBackground(context),
      appBar: AppBar(
        backgroundColor: AppTheme.pageBackground(context),
        titleSpacing: 20,
        title: const Text(
          'Chi tiêu',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Ngân sách tháng',
            onPressed: _editBudget,
            icon: const Icon(Icons.savings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: HideOnKeyboard(
        child: FloatingActionButton.extended(
          // Hai tab nằm chung một IndexedStack nên mỗi nút cần hero tag riêng.
          heroTag: 'finance_fab',
          onPressed: () => _openEditor(),
          backgroundColor: AppTheme.accent(context),
          foregroundColor: AppTheme.onAccent(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Thêm khoản'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          _buildMonthSelector(),
          const SizedBox(height: 8),
          _buildSummary(),
          const SizedBox(height: 12),
          SuggestionPanel(
            suggestions: HabitEngine.financeSuggestions(
              HabitInput(
                now: DateTime.now(),
                tasks: LocalDb.getTasksSnapshot(),
                expenses: ExpenseDb.getAll(),
                monthlyBudget: SettingsService.monthlyBudget,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildQuickAdd(),
          const SizedBox(height: 12),
          _buildCategoryBreakdown(),
          const SizedBox(height: 12),
          ..._buildTransactions(),
        ],
      ),
    );
  }

  Widget _buildMonthSelector() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Tháng trước',
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Center(
            child: Text(
              'Tháng ${_month.month}/${_month.year}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tháng sau',
          onPressed: _isCurrentMonth ? null : () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }

  Widget _buildSummary() {
    final expense = _totalExpense;
    final income = _totalIncome;
    final balance = income - expense;
    final budget = SettingsService.monthlyBudget;
    final ratio = budget > 0 ? expense / budget : 0.0;
    final budgetColor = ratio >= 1
        ? const Color(0xFFC64B3C)
        : ratio >= 0.8
        ? const Color(0xFFE08E0B)
        : const Color(0xFF25855A);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AppTheme.accent(context),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Đã chi',
              style: TextStyle(
                color: AppTheme.onAccent(context).withValues(alpha: 0.75),
              ),
            ),
            Text(
              formatMoney(expense),
              style: TextStyle(
                color: AppTheme.onAccent(context),
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryValue(
                    label: 'Thu',
                    value: formatMoney(income),
                  ),
                ),
                Expanded(
                  child: _SummaryValue(
                    label: 'Còn lại',
                    value: formatMoney(balance),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (budget > 0) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0, 1).toDouble(),
                  minHeight: 8,
                  color: budgetColor,
                  backgroundColor: AppTheme.onAccent(
                    context,
                  ).withValues(alpha: 0.24),
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: _editBudget,
                child: Text(
                  ratio >= 1
                      ? 'Vượt ngân sách ${formatMoney(expense - budget)} '
                            '(ngân sách ${formatMoneyShort(budget)})'
                      : 'Còn ${formatMoney(budget - expense)} trong ngân sách '
                            '${formatMoneyShort(budget)}',
                  style: TextStyle(
                    color: AppTheme.onAccent(context),
                    fontSize: 13,
                  ),
                ),
              ),
            ] else
              TextButton.icon(
                onPressed: _editBudget,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.onAccent(context),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.savings_outlined, size: 18),
                label: const Text('Đặt ngân sách tháng'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAdd() {
    return Row(
      children: [
        Expanded(child: _buildQuickField()),
        const SizedBox(width: 8),
        HoldToTalkButton(
          compact: true,
          idleLabel: 'Nhấn giữ để nói khoản thu chi',
          onPartial: (text) => _quickController.text = text,
          onFinished: (text) {
            _quickController.text = text;
            _quickAdd();
          },
        ),
      ],
    );
  }

  Widget _buildQuickField() {
    final field = TextField(
      controller: _quickController,
      textInputAction: TextInputAction.done,
      onChanged: (text) => setState(() {
        if (text.trim().isEmpty) {
          _quickIsIncome = null;
        }
      }),
      onSubmitted: (_) => _quickAdd(),
      decoration: InputDecoration(
        hintText: 'Cà phê 35k, lương 15tr...',
        filled: true,
        fillColor: AppTheme.inputFill(context),
        prefixIcon: const Icon(Icons.bolt_rounded),
        suffixIcon: IconButton(
          tooltip: 'Ghi',
          onPressed: _quickAdd,
          icon: const Icon(Icons.send_rounded),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [field, _buildQuickPreview()],
    );
  }

  Widget _buildCategoryBreakdown() {
    final totals = <String, int>{};
    for (final expense in _items.where((e) => !e.isIncome)) {
      totals.update(
        expense.categoryId,
        (value) => value + expense.amount,
        ifAbsent: () => expense.amount,
      );
    }
    if (totals.isEmpty) {
      return const SizedBox.shrink();
    }
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = _totalExpense;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chi theo danh mục',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _CategoryBar(
                  category: expenseCategoryFor(entry.key),
                  amount: entry.value,
                  share: entry.value / total,
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTransactions() {
    if (_items.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 48,
                color: AppTheme.faintText(context),
              ),
              const SizedBox(height: 8),
              Text(
                'Chưa có khoản thu chi nào trong tháng này',
                style: TextStyle(color: AppTheme.mutedText(context)),
              ),
            ],
          ),
        ),
      ];
    }

    final byDay = <DateTime, List<ExpenseModel>>{};
    for (final expense in _items) {
      final day = DateTime(
        expense.date.year,
        expense.date.month,
        expense.date.day,
      );
      byDay.putIfAbsent(day, () => []).add(expense);
    }

    return [
      for (final entry in byDay.entries) ...[
        _DayHeader(
          day: entry.key,
          total: entry.value.fold(0, (sum, e) => sum + e.signedAmount),
        ),
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          child: Column(
            children: [
              for (final expense in entry.value)
                Dismissible(
                  key: ValueKey(expense.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: const Color(0xFFC64B3C),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white,
                    ),
                  ),
                  confirmDismiss: (_) => _confirmDelete(expense),
                  onDismissed: (_) => _delete(expense),
                  child: _ExpenseTile(
                    expense: expense,
                    onTap: () => _openEditor(expense),
                  ),
                ),
            ],
          ),
        ),
      ],
    ];
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppTheme.onAccent(context).withValues(alpha: 0.75),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: AppTheme.onAccent(context),
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.category,
    required this.amount,
    required this.share,
  });

  final ExpenseCategory category;
  final int amount;
  final double share;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(category.icon, size: 20, color: category.color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(category.label)),
                  Text(
                    '${formatMoney(amount)} · ${(share * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: share,
                  minHeight: 6,
                  color: category.color,
                  backgroundColor: category.color.withValues(alpha: 0.12),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.total});

  final DateTime day;
  final int total;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final diff = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(day).inDays;
    final label = diff == 0
        ? 'Hôm nay'
        : diff == 1
        ? 'Hôm qua'
        : '${day.weekday == DateTime.sunday ? 'Chủ nhật' : 'Thứ ${day.weekday + 1}'}'
              ', ${day.day.toString().padLeft(2, '0')}/'
              '${day.month.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.mutedText(context),
              ),
            ),
          ),
          Text(
            formatMoney(total, withSign: true),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: total >= 0
                  ? const Color(0xFF25855A)
                  : AppTheme.mutedText(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.expense, required this.onTap});

  final ExpenseModel expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = expenseCategoryFor(expense.categoryId);
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: category.color.withValues(alpha: 0.12),
        child: Icon(category.icon, color: category.color, size: 20),
      ),
      title: Text(
        expense.note.isEmpty ? category.label : expense.note,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: expense.note.isEmpty ? null : Text(category.label),
      trailing: Text(
        formatMoney(expense.signedAmount, withSign: true),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: expense.isIncome
              ? const Color(0xFF25855A)
              : AppTheme.ink(context),
        ),
      ),
    );
  }
}

/// Hộp thoại nhập ngân sách tháng. Tự quản lý controller để nó chỉ bị hủy sau
/// khi hộp thoại đóng hẳn.
class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog();

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: SettingsService.monthlyBudget > 0
        ? SettingsService.monthlyBudget.toString()
        : '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = ExpenseTextParser.parse(_controller.text).amount;
    return AlertDialog(
      title: const Text('Ngân sách chi tiêu mỗi tháng'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,a-zA-Zệ ]')),
        ],
        decoration: InputDecoration(
          hintText: 'Ví dụ: 5tr, 8000000',
          helperText: parsed == null ? null : formatMoney(parsed),
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        if (SettingsService.monthlyBudget > 0)
          TextButton(
            onPressed: () => Navigator.of(context).pop(0),
            child: const Text('Bỏ ngân sách'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: parsed == null
              ? null
              : () => Navigator.of(context).pop(parsed),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
