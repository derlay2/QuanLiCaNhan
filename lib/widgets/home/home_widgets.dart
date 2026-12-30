import 'package:flutter/material.dart';

import '../../models/task_model.dart';
import '../../theme/app_theme.dart';

/// Các widget con của màn hình chính: lịch nhắc, tóm tắt ngày và trạng thái trống.
class ReminderCalendar extends StatelessWidget {
  const ReminderCalendar({
    super.key,
    required this.focusedMonth,
    required this.selectedDate,
    required this.tasks,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onDateSelected,
    this.onTaskDropped,
    this.onTaskHover,
  });

  final DateTime focusedMonth;
  final DateTime selectedDate;
  final List<TaskModel> tasks;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onDateSelected;

  /// Thả một công việc (kéo từ danh sách) vào một ngày để tạo bản sao ở ngày đó.
  final void Function(TaskModel task, DateTime day)? onTaskDropped;

  /// Báo ngày đang được rê tới khi kéo công việc (null khi rời khỏi ô).
  final ValueChanged<DateTime?>? onTaskHover;

  static const _monthNames = [
    'Tháng 1',
    'Tháng 2',
    'Tháng 3',
    'Tháng 4',
    'Tháng 5',
    'Tháng 6',
    'Tháng 7',
    'Tháng 8',
    'Tháng 9',
    'Tháng 10',
    'Tháng 11',
    'Tháng 12',
  ];

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(focusedMonth.year, focusedMonth.month);
    final daysInMonth = DateTime(
      focusedMonth.year,
      focusedMonth.month + 1,
      0,
    ).day;
    final leadingDays = firstDay.weekday - 1;
    final cellCount = ((leadingDays + daysInMonth + 6) ~/ 7) * 7;
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final ink = AppTheme.ink(context);
    final muted = AppTheme.mutedText(context);
    final faint = AppTheme.faintText(context);
    final warn = const Color(0xFFE08E0B);
    final done = const Color(0xFF25855A);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.cardBorder(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.notifications_active_outlined, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _monthNames[focusedMonth.month - 1],
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      TextSpan(
                        text: ' ${focusedMonth.year}',
                        style: TextStyle(
                          fontSize: 15,
                          color: muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'Tháng trước',
                visualDensity: VisualDensity.compact,
                onPressed: onPreviousMonth,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Tháng sau',
                visualDensity: VisualDensity.compact,
                onPressed: onNextMonth,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
                .map(
                  (day) => Expanded(
                    child: Center(
                      child: Text(
                        day,
                        style: TextStyle(
                          fontSize: 11,
                          color: faint,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
              childAspectRatio: 0.8,
            ),
            itemBuilder: (context, index) {
              final dayNumber = index - leadingDays + 1;
              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const SizedBox.shrink();
              }

              final date = DateTime(
                focusedMonth.year,
                focusedMonth.month,
                dayNumber,
              );
              final dayTasks = tasks
                  .where((task) => DateUtils.isSameDay(task.dueDate, date))
                  .toList();
              final isSelected = DateUtils.isSameDay(date, selectedDate);
              final isToday = DateUtils.isSameDay(date, DateTime.now());

              final cell = InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onDateSelected(date),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accent
                        : isToday
                        ? AppTheme.accentTint(context)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: isToday && !isSelected
                        ? Border.all(color: accent)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNumber',
                        style: TextStyle(
                          color: isSelected ? onAccent : ink,
                          fontWeight: isToday || isSelected
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 5,
                        child: dayTasks.isEmpty
                            ? null
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  ...dayTasks
                                      .take(3)
                                      .map(
                                        (task) => Container(
                                          width: 4,
                                          height: 4,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? onAccent
                                                : task.isCompleted
                                                ? done
                                                : warn,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              );

              if (onTaskDropped == null) {
                return cell;
              }
              return DragTarget<TaskModel>(
                onWillAcceptWithDetails: (_) => true,
                onAcceptWithDetails: (details) {
                  onTaskHover?.call(null);
                  onTaskDropped!(details.data, date);
                },
                onMove: (_) => onTaskHover?.call(date),
                onLeave: (_) => onTaskHover?.call(null),
                builder: (context, candidates, _) => candidates.isEmpty
                    ? cell
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: accent, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: cell,
                      ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              CalendarLegend(color: warn, label: 'Có nhắc'),
              const SizedBox(width: 16),
              CalendarLegend(color: done, label: 'Đã xong'),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chạm để xem ngày',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: faint),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key, required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: AppTheme.mutedText(context)),
        ),
      ],
    );
  }
}

class SelectedDaySummary extends StatelessWidget {
  const SelectedDaySummary({
    super.key,
    required this.date,
    required this.tasks,
    required this.onEdit,
    required this.onMove,
    required this.onDelete,
  });

  final DateTime date;
  final List<TaskModel> tasks;

  /// Bấm vào việc, hoặc chọn "Sửa" trong menu.
  final ValueChanged<TaskModel> onEdit;
  final ValueChanged<TaskModel> onMove;
  final ValueChanged<TaskModel> onDelete;

  String _formatDate(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day/$month/${value.year}';
  }

  String _formatTime(DateTime value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final ink = AppTheme.ink(context);
    final muted = AppTheme.mutedText(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.accentTint(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.event_note_rounded, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nhắc ngày ${_formatDate(date)}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: ink),
                ),
                const SizedBox(height: 4),
                if (tasks.isEmpty)
                  Text(
                    'Không có công việc nào được nhắc',
                    style: TextStyle(color: muted, fontSize: 13),
                  )
                else
                  for (final task in tasks) _taskRow(task, ink, muted),
              ],
            ),
          ),
          if (tasks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '${tasks.length}',
                style: TextStyle(color: accent, fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }

  Widget _taskRow(TaskModel task, Color ink, Color muted) => Material(
    type: MaterialType.transparency,
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onEdit(task),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.centerLeft,
              child: Text(
                '${_formatTime(task.dueDate!)}  ${task.title}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: task.isCompleted ? muted : ink,
                  decoration: task.isCompleted
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
          ),
        ),
        PopupMenuButton<ValueChanged<TaskModel>>(
          tooltip: 'Dời, sửa, xóa “${task.title}”',
          icon: Icon(Icons.more_vert_rounded, color: muted),
          onSelected: (action) => action(task),
          itemBuilder: (context) => [
            _menuItem(onMove, Icons.schedule_rounded, 'Dời'),
            _menuItem(onEdit, Icons.edit_outlined, 'Sửa'),
            _menuItem(onDelete, Icons.delete_outline_rounded, 'Xóa'),
          ],
        ),
      ],
    ),
  );

  static PopupMenuItem<ValueChanged<TaskModel>> _menuItem(
    ValueChanged<TaskModel> action,
    IconData icon,
    String label,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      children: [Icon(icon, size: 20), const SizedBox(width: 12), Text(label)],
    ),
  );
}

class HomeSummaryTile extends StatelessWidget {
  const HomeSummaryTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: AppTheme.mutedText(context)),
          ),
        ],
      ),
    );
  }
}

class HomeEmptyState extends StatelessWidget {
  const HomeEmptyState({super.key, required this.hasTasks});

  final bool hasTasks;

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.ink(context);
    final muted = AppTheme.mutedText(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(
            Icons.inbox_rounded,
            size: 52,
            color: AppTheme.isDark(context)
                ? AppTheme.mutedText(context)
                : Colors.blueGrey.shade200,
          ),
          const SizedBox(height: 14),
          Text(
            hasTasks ? 'Không có việc phù hợp' : 'Chưa có công việc nào',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasTasks
                ? 'Thử chọn bộ lọc khác để xem thêm.'
                : 'Bắt đầu bằng một việc nhỏ hôm nay.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
        ],
      ),
    );
  }
}
