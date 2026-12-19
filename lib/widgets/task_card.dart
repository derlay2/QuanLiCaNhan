import 'package:flutter/material.dart';

import '../models/task_model.dart';
import '../theme/app_theme.dart';
import '../utils/priority_algorithm.dart';
import '../utils/task_options.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    required this.task,
    required this.onToggleCompleted,
    required this.onEdit,
    required this.onDelete,
    this.onSpeak,
    super.key,
  });

  final TaskModel task;
  final VoidCallback onToggleCompleted;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// Có thì hiện nút đọc to tên và hạn chót của công việc.
  final VoidCallback? onSpeak;

  String _formatDateTime(DateTime dateTime) {
    final d = dateTime.day.toString().padLeft(2, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final y = dateTime.year.toString();
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final deadlineText = task.dueDate == null
        ? 'Không có hạn chót'
        : 'Hạn chót: ${_formatDateTime(task.dueDate!)}';
    final priorityStatus = PriorityAlgorithm.statusFor(task);
    final category = categoryFor(task.categoryId);
    final selectedPriority = priorityFor(task.priorityLevel);
    final recurrence = recurrenceFor(task.recurrenceType);
    final statusText = switch (priorityStatus) {
      PriorityStatus.overdue => 'Quá hạn',
      PriorityStatus.dueSoon => 'Sắp đến hạn',
      PriorityStatus.normal => 'Bình thường',
    };
    final accentColor = task.isCompleted
        ? const Color(0xFF25855A)
        : priorityStatus == PriorityStatus.overdue
        ? const Color(0xFFC65D24)
        : priorityStatus == PriorityStatus.dueSoon
        ? const Color(0xFFE08E0B)
        : const Color(0xFF176B87);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AppTheme.cardColor(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.cardBorder(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 4, 12),
        child: Row(
          children: [
            // Key theo trạng thái để hiệu ứng "nảy" chạy lại mỗi lần tích hoặc bỏ tích.
            TweenAnimationBuilder<double>(
              key: ValueKey(task.isCompleted),
              tween: Tween(begin: 0.75, end: 1.0),
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Checkbox(
                value: task.isCompleted,
                activeColor: const Color(0xFF25855A),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (_) => onToggleCompleted(),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      color: task.isCompleted
                          ? AppTheme.mutedText(context)
                          : AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _InfoPill(
                        icon: Icons.event_outlined,
                        label: deadlineText,
                        color: task.dueDate == null
                            ? Colors.blueGrey
                            : accentColor,
                      ),
                      _InfoPill(
                        icon: Icons.bolt_rounded,
                        label: '${selectedPriority.label} - $statusText',
                        color: selectedPriority.color,
                      ),
                      _InfoPill(
                        icon: category.icon,
                        label: category.label,
                        color: category.color,
                      ),
                      if (recurrence != TaskRecurrence.none)
                        _InfoPill(
                          icon: Icons.repeat_rounded,
                          label: recurrence.label,
                          color: const Color(0xFF176B87),
                        ),
                      if (task.subtasks.isNotEmpty)
                        _InfoPill(
                          icon: Icons.checklist_rounded,
                          label:
                              '${task.completedSubtaskCount}/${task.subtasks.length}',
                          color: Colors.blueGrey,
                        ),
                      if (task.attachments.isNotEmpty)
                        _InfoPill(
                          icon: Icons.attach_file_rounded,
                          label: '${task.attachments.length}',
                          color: Colors.blueGrey,
                        ),
                      if (task.note.isNotEmpty)
                        const _InfoPill(
                          icon: Icons.notes_rounded,
                          label: 'Ghi chú',
                          color: Colors.blueGrey,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            // Xếp dọc để cột nội dung có đủ chiều ngang trên màn hình hẹp.
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onSpeak != null)
                  _ActionIcon(
                    tooltip: 'Đọc công việc',
                    icon: Icons.volume_up_rounded,
                    onPressed: onSpeak!,
                  ),
                _ActionIcon(
                  tooltip: 'Sửa công việc',
                  icon: Icons.edit_outlined,
                  onPressed: onEdit,
                ),
                _ActionIcon(
                  tooltip: 'Xóa công việc',
                  icon: Icons.delete_outline_rounded,
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      iconSize: 20,
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.grey.shade600),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
