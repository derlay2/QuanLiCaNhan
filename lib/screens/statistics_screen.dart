import 'package:flutter/material.dart';

import '../ai/life_data.dart';
import '../database/local_db.dart';
import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/task_options.dart';
import '../utils/task_stats.dart';

class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tasks = LocalDb.getTasksSnapshot();
    final completed = tasks.where((task) => task.isCompleted).length;
    final pending = tasks.length - completed;
    final overdue = tasks.where((task) {
      return !task.isCompleted &&
          task.dueDate != null &&
          task.dueDate!.isBefore(DateTime.now());
    }).length;
    final recurring = tasks
        .where(
          (task) => recurrenceFor(task.recurrenceType) != TaskRecurrence.none,
        )
        .length;
    final completionRate = tasks.isEmpty
        ? 0
        : (completed / tasks.length * 100).round();
    final now = DateTime.now();
    final perDay = TaskStats.completedPerDay(tasks, now: now);
    final thisWeek = TaskStats.completedThisWeek(tasks, now: now);
    final streak = TaskStats.currentStreak(tasks, now: now);
    final bestStreak = TaskStats.longestStreak(tasks);
    final dueThisWeek = tasks.where((task) {
      final dueDate = task.dueDate;
      return !task.isCompleted &&
          dueDate != null &&
          !dueDate.isBefore(now) &&
          dueDate.isBefore(now.add(const Duration(days: 7)));
    }).length;
    final categoryTotals = <String, int>{};
    final categoryCompleted = <String, int>{};
    for (final task in tasks) {
      categoryTotals.update(
        task.categoryId,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
      if (task.isCompleted) {
        categoryCompleted.update(
          task.categoryId,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F8),
        title: const Text('Thống kê'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(
            'Tổng quan công việc',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: [
              _StatTile(
                label: 'Tổng số',
                value: '${tasks.length}',
                icon: Icons.checklist_rounded,
              ),
              _StatTile(
                label: 'Đã hoàn thành',
                value: '$completed',
                icon: Icons.task_alt_rounded,
              ),
              _StatTile(
                label: 'Đang làm',
                value: '$pending',
                icon: Icons.timelapse_rounded,
              ),
              _StatTile(
                label: 'Quá hạn',
                value: '$overdue',
                icon: Icons.warning_amber_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _StreakCard(streak: streak, bestStreak: bestStreak),
          const SizedBox(height: 12),
          _WeeklyChart(perDay: perDay, thisWeek: thisWeek),
          const SizedBox(height: 12),
          _LifeSection(tasks: tasks),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tiến độ hoàn thành',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: tasks.isEmpty ? 0 : completed / tasks.length,
                  ),
                  const SizedBox(height: 8),
                  Text('$completionRate% công việc đã hoàn thành'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.repeat_rounded),
                  title: const Text('Công việc lặp lại'),
                  trailing: Text('$recurring'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.date_range_rounded),
                  title: const Text('Đến hạn trong 7 ngày tới'),
                  trailing: Text('$dueThisWeek'),
                ),
              ],
            ),
          ),
          if (categoryTotals.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Theo danh mục',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: categoryTotals.entries.map((entry) {
                  final category = categoryFor(entry.key);
                  final done = categoryCompleted[entry.key] ?? 0;
                  return ListTile(
                    leading: Icon(category.icon, color: category.color),
                    title: Text(category.label),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LinearProgressIndicator(
                        value: done / entry.value,
                        color: category.color,
                        backgroundColor: category.color.withValues(alpha: 0.15),
                      ),
                    ),
                    trailing: Text('$done/${entry.value}'),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: const Color(0xFF176B87)),
            Text(
              value,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            Text(label, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.streak, required this.bestStreak});

  final int streak;
  final int bestStreak;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              size: 40,
              color: streak > 0 ? const Color(0xFFE0620B) : Colors.grey,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$streak ngày liên tiếp',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    streak > 0
                        ? 'Kỷ lục: $bestStreak ngày. Giữ vững phong độ!'
                        : 'Hoàn thành một việc hôm nay để bắt đầu chuỗi',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyChart extends StatelessWidget {
  const _WeeklyChart({required this.perDay, required this.thisWeek});

  final List<DailyCount> perDay;
  final int thisWeek;

  static const _weekdayLabels = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  static const _barHeight = 90.0;

  @override
  Widget build(BuildContext context) {
    final maxCount = perDay.fold<int>(
      0,
      (max, day) => day.count > max ? day.count : max,
    );
    final today = DateTime.now();

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hoàn thành 7 ngày qua',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Tuần này: $thisWeek việc',
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: perDay.map((day) {
                final isToday =
                    day.day.year == today.year &&
                    day.day.month == today.month &&
                    day.day.day == today.day;
                final height = maxCount == 0
                    ? 4.0
                    : 4 + (_barHeight - 4) * day.count / maxCount;
                return Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${day.count}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: height,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: isToday
                              ? const Color(0xFF176B87)
                              : const Color(0xFF176B87).withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _weekdayLabels[day.day.weekday - 1],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isToday
                              ? FontWeight.w800
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chi tiêu tháng và buổi tập trong tuần, tính bằng [LifeStats] để khớp với
/// widget và trợ lý hỏi đáp.
class _LifeSection extends StatelessWidget {
  const _LifeSection({required this.tasks});

  final List<TaskModel> tasks;

  @override
  Widget build(BuildContext context) {
    final stats = LifeStats.compute(LifeData.load(tasks));
    final budget = stats.monthlyBudget;
    final ratio = budget > 0
        ? (stats.monthSpent / budget).clamp(0.0, 1.0).toDouble()
        : null;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chi tiêu & sức khỏe',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            _LifeRow(
              label: 'Chi tháng này',
              value: formatMoney(stats.monthSpent),
            ),
            _LifeRow(
              label: 'Tháng trước',
              value: formatMoney(stats.lastMonthSpent),
            ),
            if (stats.topCategory != null)
              _LifeRow(
                label: 'Chi nhiều nhất',
                value:
                    '${stats.topCategory} (${formatMoney(stats.topCategoryAmount)})',
              ),
            if (ratio != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: ratio),
              const SizedBox(height: 4),
              Text(
                stats.monthSpent <= budget
                    ? 'Còn ${formatMoney(budget - stats.monthSpent)} trong ngân sách'
                    : 'Vượt ngân sách ${formatMoney(stats.monthSpent - budget)}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
            ],
            const Divider(height: 24),
            _LifeRow(
              label: 'Buổi tập tuần này',
              value: stats.workoutsPlanned > 0
                  ? '${stats.workoutsThisWeek}/${stats.workoutsPlanned}'
                  : 'Chưa có hồ sơ',
            ),
            if (stats.bmi != null)
              _LifeRow(
                label: 'BMI tham khảo',
                value: '${stats.bmi!.toStringAsFixed(1)} · ${stats.bmiLabel}',
              ),
          ],
        ),
      ),
    );
  }
}

class _LifeRow extends StatelessWidget {
  const _LifeRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
