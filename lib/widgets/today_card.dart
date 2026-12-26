import 'package:flutter/material.dart';

import '../ai/today_overview.dart';
import '../ai/workout_scheduler.dart';
import '../models/task_model.dart';
import '../theme/app_theme.dart';
import '../utils/expense_options.dart';

/// Thẻ "Hôm nay" ở trang chính: việc, tiền và sức khỏe trong một chỗ. Bấm vào
/// dòng nào thì mở phần đó.
class TodayCard extends StatelessWidget {
  const TodayCard({
    required this.overview,
    required this.onOpenTasks,
    required this.onOpenFinance,
    required this.onOpenHealth,
    required this.onOpenTask,
    this.onOpenFixedCosts,
    super.key,
  });

  final TodayOverview overview;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenFinance;
  final VoidCallback onOpenHealth;
  final ValueChanged<TaskModel> onOpenTask;
  final VoidCallback? onOpenFixedCosts;

  static const _warning = Color(0xFFC64B3C);
  static const _good = Color(0xFF25855A);

  static String _time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';

  /// Làm tròn xuống nghìn, để không gợi ý chi quá mức cho phép.
  static String _money(int amount) => formatMoney(amount ~/ 1000 * 1000);

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppTheme.cardBorder(context)),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          _tasks(context),
          _finance(context),
          if (overview.canSpend != null &&
              overview.reserved > 0 &&
              onOpenFixedCosts != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 60),
                child: TextButton(
                  onPressed: onOpenFixedCosts,
                  child: const Text('Xem khoản đã chừa'),
                ),
              ),
            ),
          _health(context),
          if (overview.risky case (final task, final risk))
            _row(
              context,
              icon: Icons.timelapse_rounded,
              color: _warning,
              title: 'Dễ trễ: ${task.title}',
              subtitle:
                  'Hạn ${_time(task.dueDate!)} ngày ${task.dueDate!.day}/'
                  '${task.dueDate!.month}. ${risk.reason}',
              onTap: () => onOpenTask(task),
            ),
        ],
      ),
    ),
  );

  Widget _tasks(BuildContext context) {
    final TodayOverview(:done, :total) = overview;
    final allDone = total > 0 && done >= total;
    return _row(
      context,
      icon: allDone ? Icons.emoji_events_rounded : Icons.checklist_rounded,
      color: allDone ? _good : AppTheme.accent(context),
      title: total == 0
          ? 'Hôm nay chưa có việc nào'
          : 'Hôm nay: $done/$total việc',
      subtitle: total == 0
          ? 'Bấm để xem mọi công việc'
          : allDone
          ? 'Xong hết việc hôm nay. Nghỉ một chút nhé!'
          : 'Hoàn thành thêm ${total - done} việc để xong hôm nay.',
      progress: total == 0 ? null : done / total,
      onTap: onOpenTasks,
    );
  }

  Widget _finance(BuildContext context) {
    final left = overview.canSpend;
    final spent = overview.spentToday;
    final spentText = spent == 0
        ? 'Hôm nay chưa ghi khoản chi nào'
        : 'Hôm nay đã chi ${formatMoney(spent)}';
    return _row(
      context,
      icon: Icons.account_balance_wallet_rounded,
      color: left != null && left < 0 ? _warning : _good,
      title: left == null
          ? spentText
          : left > 0
          ? 'Hôm nay còn nên chi ${_money(left)}'
          : left == 0
          ? 'Hôm nay đã chi vừa đủ'
          : 'Hôm nay đã chi quá ${formatMoney(-left)}',
      subtitle: left == null
          ? 'Đặt ngân sách tháng để biết còn nên chi bao nhiêu'
          : overview.reserved == 0
          ? spentText
          : '$spentText. Đã chừa ${formatMoney(overview.reserved)} khoản cố '
                'định chưa trả.',
      onTap: onOpenFinance,
    );
  }

  Widget _health(BuildContext context) {
    final workout = overview.workout;
    if (workout != null) {
      final name = workout.title.substring(WorkoutSession.titlePrefix.length);
      return _row(
        context,
        icon: Icons.directions_run_rounded,
        color: workout.isCompleted ? _good : AppTheme.accent(context),
        title: workout.isCompleted
            ? 'Đã tập xong: $name'
            : 'Tập lúc ${_time(workout.dueDate!)}: $name',
        subtitle: workout.isCompleted
            ? 'Buổi tập hôm nay đã hoàn thành'
            : 'Bấm để xem hoặc đổi giờ',
        onTap: () => onOpenTask(workout),
      );
    }
    final planned = overview.plannedActivity;
    return _row(
      context,
      icon: Icons.directions_run_rounded,
      color: AppTheme.accent(context),
      title: !overview.hasHealthProfile
          ? 'Chưa có lộ trình vận động'
          : planned == null
          ? 'Hôm nay là ngày nghỉ tập'
          : 'Chưa xếp giờ: $planned',
      subtitle: !overview.hasHealthProfile
          ? 'Bấm để lập lộ trình hợp với bạn'
          : planned == null
          ? 'Bấm để xem lộ trình cả tuần'
          : 'Bấm để thêm buổi tập vào lịch',
      onTap: onOpenHealth,
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    double? progress,
  }) => ListTile(
    dense: true,
    leading: Icon(icon, color: color),
    title: Text(
      title,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppTheme.ink(context),
      ),
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: AppTheme.mutedText(context)),
        ),
        if (progress != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            // Thanh chạy mượt khi tiến độ thay đổi.
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                // Tiêu đề đã đọc "1/2 việc", khỏi đọc thêm phần trăm.
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
    onTap: onTap,
  );
}
