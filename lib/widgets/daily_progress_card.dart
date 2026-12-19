import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Thanh tiến độ việc trong ngày. Chỉ hiện khi hôm nay có công việc.
/// Khi xong hết thì đổi lời nhắn để cho người dùng một cảm giác hoàn thành nhẹ nhàng.
class DailyProgressCard extends StatelessWidget {
  const DailyProgressCard({required this.done, required this.total, super.key});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total == 0) {
      return const SizedBox.shrink();
    }
    final allDone = done >= total;
    final progress = (done / total).clamp(0.0, 1.0);
    final accent = allDone ? const Color(0xFF25855A) : AppTheme.accent(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                allDone
                    ? Icons.emoji_events_rounded
                    : Icons.trending_up_rounded,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Hôm nay: $done/$total việc',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Thanh chạy mượt khi tiến độ thay đổi.
          TweenAnimationBuilder<double>(
            tween: Tween(end: progress),
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 8,
                color: accent,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            allDone
                ? 'Xong hết việc hôm nay. Nghỉ một chút nhé!'
                : 'Hoàn thành thêm ${total - done} việc để xong hôm nay.',
            style: TextStyle(fontSize: 12, color: AppTheme.mutedText(context)),
          ),
        ],
      ),
    );
  }
}
