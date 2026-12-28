import 'package:flutter/material.dart';

import '../services/habit_repository.dart';
import '../services/undo.dart';
import '../theme/app_theme.dart';
import 'undo_bar.dart';

/// Khu vực riêng cho việc lặp lại hằng ngày (tập thể dục, đọc sách, uống nước).
/// Mỗi thói quen hiện chuỗi ngày liên tiếp và nút đánh dấu hôm nay.
class HabitTrackerCard extends StatefulWidget {
  const HabitTrackerCard({super.key});

  @override
  State<HabitTrackerCard> createState() => _HabitTrackerCardState();
}

class _HabitTrackerCardState extends State<HabitTrackerCard> {
  /// Thói quen vừa xóa, còn lấy lại được cho tới lần xóa hoặc thêm tiếp theo.
  ({String name, Undo undo})? _removed;

  Future<void> _addHabit() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _AddHabitDialog(),
    );
    if (name != null) {
      await HabitRepository.add(name);
      if (mounted) setState(() => _removed = null);
    }
  }

  Future<void> _confirmRemove(Habit habit) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa thói quen?'),
        content: Text('“${habit.name}” và toàn bộ chuỗi ngày sẽ bị xóa.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await HabitRepository.remove(habit.id);
    if (!mounted) return;
    setState(
      () => _removed = (
        name: habit.name,
        undo: Undo(
          () => HabitRepository.merge(habit.id, habit.name, habit.days),
        ),
      ),
    );
  }

  Future<void> _undoRemove(Undo undo) async {
    await undo.run();
    if (mounted) setState(() => _removed = null);
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.cardBorder(context)),
      ),
      child: ValueListenableBuilder<List<Habit>>(
        valueListenable: HabitRepository.habits,
        builder: (context, habits, _) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.repeat_rounded, color: AppTheme.accent(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Thói quen hằng ngày',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _addHabit,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Thêm'),
                  ),
                ],
              ),
              Text(
                'Việc lặp lại mỗi ngày, tách khỏi công việc đột xuất.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.mutedText(context),
                ),
              ),
              if (habits.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Chưa có thói quen nào. Thêm một thói quen để bắt đầu chuỗi ngày.',
                    style: TextStyle(color: AppTheme.mutedText(context)),
                  ),
                )
              else
                for (final habit in habits)
                  _HabitRow(
                    habit: habit,
                    today: today,
                    onToggle: () => HabitRepository.toggleDay(habit.id, today),
                    onRemove: () => _confirmRemove(habit),
                  ),
              if (_removed case final removed?)
                UndoRow(
                  message: 'Đã xóa “${removed.name}”',
                  onUndo: () => _undoRemove(removed.undo),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.habit,
    required this.today,
    required this.onToggle,
    required this.onRemove,
  });

  final Habit habit;
  final DateTime today;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final done = habit.isDoneOn(today);
    final streak = habit.streakOn(today);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Checkbox(value: done, onChanged: (_) => onToggle()),
          Expanded(
            child: Text(
              habit.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.ink(context),
              ),
            ),
          ),
          Icon(
            Icons.local_fire_department_rounded,
            size: 18,
            color: streak > 0
                ? const Color(0xFFE08E0B)
                : AppTheme.mutedText(context),
          ),
          const SizedBox(width: 4),
          Text(
            '$streak ngày',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.ink(context),
            ),
          ),
          IconButton(
            tooltip: 'Xóa thói quen',
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _AddHabitDialog extends StatefulWidget {
  const _AddHabitDialog();

  @override
  State<_AddHabitDialog> createState() => _AddHabitDialogState();
}

class _AddHabitDialogState extends State<_AddHabitDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thói quen mới'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(
          hintText: 'Ví dụ: Tập thể dục 20 phút',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
