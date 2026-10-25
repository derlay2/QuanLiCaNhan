import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/task_stats.dart';

TaskModel _completedAt(DateTime? completedAt, {bool isCompleted = true}) {
  return TaskModel(
    id: '${completedAt?.microsecondsSinceEpoch}',
    title: 'Viec',
    createdAt: DateTime(2026, 1, 1),
    isCompleted: isCompleted,
    completedAt: completedAt,
  );
}

void main() {
  final now = DateTime(2026, 9, 24, 20); // thu Nam

  test('dem viec hoan thanh theo tung ngay', () {
    final tasks = [
      _completedAt(DateTime(2026, 9, 24, 8)),
      _completedAt(DateTime(2026, 9, 24, 9)),
      _completedAt(DateTime(2026, 9, 22, 10)),
      _completedAt(DateTime(2026, 9, 10)),
      _completedAt(null),
    ];
    final perDay = TaskStats.completedPerDay(tasks, now: now);

    expect(perDay, hasLength(7));
    expect(perDay.first.day, DateTime(2026, 9, 18));
    expect(perDay.last.day, DateTime(2026, 9, 24));
    expect(perDay.last.count, 2);
    expect(perDay[4].count, 1);
  });

  test('dem viec hoan thanh tu thu Hai tuan nay', () {
    final tasks = [
      _completedAt(DateTime(2026, 9, 21, 7)), // thu Hai
      _completedAt(DateTime(2026, 9, 20, 23)), // Chu nhat tuan truoc
      _completedAt(DateTime(2026, 9, 24)),
    ];
    expect(TaskStats.completedThisWeek(tasks, now: now), 2);
  });

  test('chuoi ngay lien tiep van giu neu hom nay chua lam', () {
    final tasks = [
      _completedAt(DateTime(2026, 9, 23)),
      _completedAt(DateTime(2026, 9, 22)),
      _completedAt(DateTime(2026, 9, 21)),
      _completedAt(DateTime(2026, 9, 19)),
    ];
    expect(TaskStats.currentStreak(tasks, now: now), 3);
    expect(TaskStats.currentStreak(tasks, now: DateTime(2026, 9, 26)), 0);
  });

  test('bo qua viec da bo hoan thanh va tim chuoi dai nhat', () {
    final tasks = [
      _completedAt(DateTime(2026, 9, 1)),
      _completedAt(DateTime(2026, 9, 2)),
      _completedAt(DateTime(2026, 9, 3)),
      _completedAt(DateTime(2026, 9, 24)),
      _completedAt(DateTime(2026, 9, 23), isCompleted: false),
    ];
    expect(TaskStats.currentStreak(tasks, now: now), 1);
    expect(TaskStats.longestStreak(tasks), 3);
  });
}
