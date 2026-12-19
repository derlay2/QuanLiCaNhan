import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/routine_engine.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(String title, DateTime start, DateTime end) => TaskModel(
  id: '${title}_${start.millisecondsSinceEpoch}',
  title: title,
  createdAt: start,
  dueDate: start,
  endAt: end,
);

void main() {
  // 19/12/2026 là thứ Bảy. Hai tuần làm việc trước đó: 7/12–18/12.
  final now = DateTime(2026, 12, 19, 8);
  final workdays = [
    for (final day in [7, 8, 9, 10, 11, 14, 15, 16, 17, 18])
      DateTime(2026, 12, day),
  ];

  test(
    'việc lặp mỗi ngày làm việc cùng khung giờ được học là thói quen hằng ngày',
    () {
      final tasks = [
        for (final day in workdays)
          _task(
            'Đi làm',
            day.add(const Duration(hours: 7)),
            day.add(const Duration(hours: 11)),
          ),
      ];
      final routines = RoutineEngine.learn(tasks, now);

      expect(routines, hasLength(1));
      expect(routines.single.cadence, RoutineCadence.daily);
      expect(routines.single.timeLabel, '7h–11h');
      expect(routines.single.occurrences, 10);
    },
  );

  test(
    'việc chỉ xuất hiện vài lần ở cùng một thứ thì là thói quen hằng tuần',
    () {
      // 1, 8, 15/12/2026 đều là thứ Ba.
      final tuesdays = [
        for (final day in [1, 8, 15]) DateTime(2026, 12, day),
      ];
      final tasks = [
        for (final day in tuesdays)
          _task(
            'Họp nhóm',
            day.add(const Duration(hours: 9)),
            day.add(const Duration(hours: 10)),
          ),
      ];
      final routines = RoutineEngine.learn(tasks, DateTime(2026, 12, 19));

      expect(routines, hasLength(1));
      expect(routines.single.cadence, RoutineCadence.weekly);
      expect(routines.single.weekday, DateTime.tuesday);
    },
  );

  test('dưới 3 lần thì chưa coi là thói quen', () {
    final tasks = [
      _task('Đi học', DateTime(2026, 12, 14, 10), DateTime(2026, 12, 14, 14)),
      _task('Đi học', DateTime(2026, 12, 15, 10), DateTime(2026, 12, 15, 14)),
    ];
    expect(RoutineEngine.learn(tasks, now), isEmpty);
  });

  test(
    'hai việc trùng giờ trong tương lai: khuyên bỏ việc không phải thói quen',
    () {
      final tasks = [
        for (final day in workdays)
          _task(
            'Đi làm',
            day.add(const Duration(hours: 7)),
            day.add(const Duration(hours: 11)),
          ),
        // Việc sắp tới trùng 10h–11h với "Đi làm".
        _task('Đi học', DateTime(2026, 12, 21, 10), DateTime(2026, 12, 21, 14)),
        _task('Đi làm', DateTime(2026, 12, 21, 7), DateTime(2026, 12, 21, 11)),
      ];
      final routines = RoutineEngine.learn(tasks, now);
      final conflicts = RoutineEngine.conflicts(tasks, now, routines: routines);

      expect(conflicts, hasLength(1));
      final conflict = conflicts.single;
      expect(conflict.drop.title, 'Đi học');
      expect(conflict.keep.title, 'Đi làm');
      expect(conflict.advice, contains('10h–11h'));
      expect(conflict.advice, contains('thói quen đều đặn'));
    },
  );

  test('hai việc không chạm nhau về giờ thì không báo trùng', () {
    final tasks = [
      _task('Đi làm', DateTime(2026, 12, 21, 7), DateTime(2026, 12, 21, 11)),
      _task('Đi học', DateTime(2026, 12, 21, 11), DateTime(2026, 12, 21, 14)),
    ];
    expect(RoutineEngine.conflicts(tasks, now), isEmpty);
  });

  test('việc đã hoàn thành không tham gia kiểm tra trùng giờ', () {
    final done = _task(
      'Đi học',
      DateTime(2026, 12, 21, 10),
      DateTime(2026, 12, 21, 14),
    )..isCompleted = true;
    final tasks = [
      _task('Đi làm', DateTime(2026, 12, 21, 7), DateTime(2026, 12, 21, 11)),
      done,
    ];
    expect(RoutineEngine.conflicts(tasks, now), isEmpty);
  });
}
