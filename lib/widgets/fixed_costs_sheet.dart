import 'package:flutter/material.dart';

import '../ai/spending_forecast.dart';
import '../theme/app_theme.dart';
import '../utils/expense_options.dart';

/// Các khoản app đang chừa tiền. Khoản nào không còn trả nữa (đã chuyển trọ, đã
/// hủy gói) thì người dùng báo ở đây, vì app chỉ thấy là tháng này chưa ghi.
Future<void> showFixedCostsSheet(BuildContext context, List<FixedCost> costs) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FixedCostsSheet(costs: costs),
    );

class FixedCostsSheet extends StatefulWidget {
  const FixedCostsSheet({required this.costs, super.key});

  final List<FixedCost> costs;

  @override
  State<FixedCostsSheet> createState() => _FixedCostsSheetState();
}

class _FixedCostsSheetState extends State<FixedCostsSheet> {
  final _ended = <FixedCost>{};

  Future<void> _toggle(FixedCost cost) async {
    final isEnded = _ended.contains(cost);
    await (isEnded ? cost.resume() : cost.end());
    if (mounted) {
      setState(() => isEnded ? _ended.remove(cost) : _ended.add(cost));
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Khoản cố định chưa trả tháng này',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'App đoán từ các tháng trước. Khoản nào bạn không còn trả thì bấm '
            '"Đã thôi trả", app sẽ không chừa tiền và không nhắc nữa.',
            style: TextStyle(fontSize: 13, color: AppTheme.mutedText(context)),
          ),
          const SizedBox(height: 8),
          for (final cost in widget.costs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                cost.note,
                style: TextStyle(
                  decoration: _ended.contains(cost)
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              subtitle: Text(
                _ended.contains(cost)
                    ? 'Không chừa tiền nữa'
                    : 'Khoảng ${formatMoney(cost.amount)} mỗi tháng',
              ),
              trailing: TextButton(
                onPressed: () => _toggle(cost),
                child: Text(_ended.contains(cost) ? 'Hoàn tác' : 'Đã thôi trả'),
              ),
            ),
        ],
      ),
    ),
  );
}
