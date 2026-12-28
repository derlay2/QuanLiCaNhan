import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/category_learner.dart';
import '../database/expense_db.dart';
import '../models/expense_model.dart';
import '../services/undo.dart';
import '../utils/expense_options.dart';
import '../widgets/hold_to_talk_button.dart';
import '../widgets/undo_bar.dart';

/// Thêm hoặc sửa một khoản thu/chi.
class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({this.expense, this.initialDate, super.key});

  final ExpenseModel? expense;

  /// Ngày mặc định khi thêm mới (ví dụ ngày đang xem trong tháng trước).
  final DateTime? initialDate;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  late bool _isIncome;
  late String _categoryId;
  late DateTime _date;
  bool _categoryManual = false;
  bool _isSaving = false;

  bool get _isEditing => widget.expense != null;

  static const _quickAmounts = [20000, 50000, 100000, 200000, 500000];

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    _isIncome = expense?.isIncome ?? false;
    _categoryId = expense?.categoryId ?? defaultCategoryId(isIncome: _isIncome);
    _date = expense?.date ?? widget.initialDate ?? DateTime.now();
    if (expense != null) {
      _amountController.text = expense.amount.toString();
      _noteController.text = expense.note;
      _categoryManual = true;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int? get _amount {
    final text = _amountController.text.trim();
    if (text.isEmpty) {
      return null;
    }
    return ExpenseTextParser.parse(text).amount;
  }

  void _setType(bool isIncome) {
    setState(() {
      _isIncome = isIncome;
      if (expenseCategoryFor(_categoryId).isIncome != isIncome) {
        _categoryId = defaultCategoryId(isIncome: isIncome);
        _categoryManual = false;
      }
    });
  }

  /// Đoán danh mục từ ghi chú khi người dùng chưa tự chọn.
  void _onNoteChanged(String note) {
    if (_categoryManual) {
      return;
    }
    final guess = CategoryLearner.guess(
      note,
      isIncome: _isIncome,
      history: ExpenseDb.getAll(),
    );
    if (guess != null) {
      setState(() => _categoryId = guess);
    }
  }

  /// Điền form từ câu nói, ví dụ "ăn trưa 45k hôm qua".
  void _applyVoice(String text) {
    final parsed = ExpenseTextParser.parse(text);
    setState(() {
      if (parsed.isIncome != _isIncome) {
        _isIncome = parsed.isIncome;
        _categoryManual = false;
      }
      if (parsed.amount != null) {
        _amountController.text = parsed.amount.toString();
      }
      _noteController.text = parsed.note;
      _categoryId =
          CategoryLearner.guess(
            parsed.note,
            isIncome: parsed.isIncome,
            history: ExpenseDb.getAll(),
          ) ??
          defaultCategoryId(isIncome: parsed.isIncome);
      if (parsed.date != null) {
        _date = parsed.date!;
      }
    });
    if (parsed.amount == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Chưa nghe thấy số tiền, hãy nhập thêm'),
          ),
        );
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _isSaving = true);

    final amount = _amount!;
    final expense = widget.expense;
    if (expense == null) {
      await ExpenseDb.add(
        amount: amount,
        isIncome: _isIncome,
        categoryId: _categoryId,
        date: _date,
        note: _noteController.text,
      );
    } else {
      expense
        ..amount = amount
        ..isIncome = _isIncome
        ..categoryId = _categoryId
        ..date = _date
        ..note = _noteController.text.trim();
      await ExpenseDb.update(expense);
    }

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa khoản này?'),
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
    if (confirmed == true) {
      final deleted = widget.expense!.copy();
      await ExpenseDb.delete(deleted.id);
      if (mounted) {
        // Màn này đóng lại, nút hoàn tác hiện ở trang Chi tiêu.
        showUndo(
          ScaffoldMessenger.of(context),
          'Đã xóa ${formatMoney(deleted.amount)}',
          Undo(() => ExpenseDb.restore(deleted)),
        );
        Navigator.of(context).pop(true);
      }
    }
  }

  String _formatDate(DateTime date) {
    final today = DateTime.now();
    final d = DateTime(date.year, date.month, date.day);
    final diff = DateTime(today.year, today.month, today.day).difference(d);
    if (diff.inDays == 0) {
      return 'Hôm nay';
    }
    if (diff.inDays == 1) {
      return 'Hôm qua';
    }
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final accent = _isIncome
        ? const Color(0xFF25855A)
        : const Color(0xFFC64B3C);
    final amount = _amount;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F8),
        title: Text(_isEditing ? 'Sửa khoản thu chi' : 'Thêm khoản thu chi'),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: 'Xóa',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.arrow_upward_rounded),
                    label: Text('Chi'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.arrow_downward_rounded),
                    label: Text('Thu'),
                  ),
                ],
                selected: {_isIncome},
                onSelectionChanged: (selection) => _setType(selection.first),
              ),
              const SizedBox(height: 12),
              HoldToTalkButton(
                idleLabel: 'Nhấn giữ để nói, ví dụ "ăn trưa 45k"',
                onFinished: _applyVoice,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                autofocus: !_isEditing,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'[0-9.,a-zA-Zàáạảãâầấậẩẫăằắặẳẵđêềếệểễ ]'),
                  ),
                ],
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
                decoration: InputDecoration(
                  labelText: 'Số tiền',
                  hintText: 'Ví dụ: 35k, 1tr2, 150000',
                  helperText: amount == null ? null : formatMoney(amount),
                  helperStyle: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: Icon(
                    _isIncome ? Icons.add_rounded : Icons.remove_rounded,
                    color: accent,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
                validator: (_) =>
                    (_amount ?? 0) <= 0 ? 'Nhập số tiền hợp lệ' : null,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final quick in _quickAmounts)
                    ActionChip(
                      label: Text(formatMoneyShort(quick)),
                      onPressed: () => setState(
                        () => _amountController.text = quick.toString(),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Danh mục',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in categoriesFor(isIncome: _isIncome))
                    ChoiceChip(
                      avatar: Icon(
                        category.icon,
                        size: 18,
                        color: _categoryId == category.id
                            ? Colors.white
                            : category.color,
                      ),
                      label: Text(category.label),
                      selected: _categoryId == category.id,
                      selectedColor: category.color,
                      labelStyle: TextStyle(
                        color: _categoryId == category.id ? Colors.white : null,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _categoryId = category.id;
                        _categoryManual = true;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: 'Ghi chú',
                  hintText: _isIncome
                      ? 'Ví dụ: Lương tháng 9'
                      : 'Ví dụ: Cà phê',
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.notes_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                maxLength: 200,
                onChanged: _onNoteChanged,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pickDate,
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  foregroundColor: const Color(0xFF172B35),
                  side: BorderSide(color: Colors.black.withValues(alpha: 0.1)),
                ),
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text('Ngày: ${_formatDate(_date)}'),
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(_isEditing ? 'Lưu thay đổi' : 'Lưu'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
