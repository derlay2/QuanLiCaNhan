import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/task_money.dart';
import '../utils/expense_options.dart';

/// Hỏi ghi khoản tiền của việc vừa xong. Trả về khoản đã sửa khi người dùng bấm
/// ghi, `declined` khi bấm "Không ghi". Đóng bảng thì không coi là trả lời.
Future<({ParsedExpense? money, bool declined})> showRecordExpenseSheet(
  BuildContext context,
  TaskExpense offer,
) async =>
    await showModalBottomSheet<({ParsedExpense? money, bool declined})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RecordExpenseSheet(offer: offer),
    ) ??
    (money: null, declined: false);

class RecordExpenseSheet extends StatefulWidget {
  const RecordExpenseSheet({required this.offer, super.key});

  final TaskExpense offer;

  @override
  State<RecordExpenseSheet> createState() => _RecordExpenseSheetState();
}

class _RecordExpenseSheetState extends State<RecordExpenseSheet> {
  late final _amount = TextEditingController(text: '${widget.offer.amount}');
  late String _categoryId = widget.offer.categoryId;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _value => int.tryParse(_amount.text) ?? 0;

  void _save() => Navigator.of(context).pop((
    money: ParsedExpense(
      note: widget.offer.note,
      amount: _value,
      isIncome: widget.offer.isIncome,
      categoryId: _categoryId,
    ),
    declined: false,
  ));

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final kind = offer.isIncome ? 'thu' : 'chi';
    final past = offer.pastAmounts;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ghi khoản $kind cho "${offer.note}"?',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              past.isEmpty
                  ? 'Số tiền lấy từ tên việc.'
                  : 'Đoán từ ${past.length} lần trước: '
                        '${past.map(formatMoneyShort).join(', ')}. Sửa lại nếu '
                        'lần này khác.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Số tiền',
                helperText: formatMoney(_value),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _categoryId,
              decoration: const InputDecoration(
                labelText: 'Nhóm',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final category in categoriesFor(isIncome: offer.isIncome))
                  DropdownMenuItem(
                    value: category.id,
                    child: Text(category.label),
                  ),
              ],
              onChanged: (id) => setState(() => _categoryId = id!),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop((money: null, declined: true)),
                  child: const Text('Không ghi'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _value > 0 ? _save : null,
                  child: Text('Ghi $kind'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
