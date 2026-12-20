// Benchmark các thuật toán thuần Dart trên máy phát triển.
// Chạy: flutter test benchmark/algorithm_benchmark_test.dart
// Mỗi phép đo: 2 lần khởi động, 15 lần đo, lấy trung vị (median) và min/max.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/habit_engine.dart';
import 'package:quan_ly_ca_nhan/ai/llm_guard.dart';
import 'package:quan_ly_ca_nhan/ai/routine_engine.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

const _titles = [
  'Đi làm',
  'Đi học',
  'Làm thêm',
  'Giỗ ông nội',
  'Cúng rằm',
  'Tập gym',
  'Họp nhóm',
  'Nộp báo cáo',
  'Đọc sách',
  'Uống thuốc',
  'Đi chợ',
  'Nấu cơm',
  'Học tiếng Anh',
  'Gọi mẹ',
  'Đóng tiền nhà',
  'Tưới cây',
  'Dọn nhà',
  'Thể dục',
  'Ôn thi',
  'Gặp khách',
];

List<TaskModel> _makeTasks(int count, DateTime now, Random random) {
  final tasks = <TaskModel>[];
  for (var i = 0; i < count; i++) {
    final dayOffset = random.nextInt(150) - 120; // -120 .. +29 ngày
    final day = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(Duration(days: dayOffset));
    final startHour = 6 + random.nextInt(12);
    final start = day.add(
      Duration(hours: startHour, minutes: random.nextInt(2) * 30),
    );
    final end = start.add(Duration(hours: 1 + random.nextInt(4)));
    tasks.add(
      TaskModel(
        id: 't$i',
        title: _titles[random.nextInt(_titles.length)],
        createdAt: start.subtract(const Duration(days: 1)),
        dueDate: start,
        endAt: end,
        isCompleted: random.nextBool(),
        priorityLevel: random.nextInt(3),
      ),
    );
  }
  return tasks;
}

/// Đo [body] và trả về danh sách thời gian (micro giây), bỏ 2 lần khởi động.
List<double> _measure(void Function() body, {int runs = 15, int warmup = 2}) {
  for (var i = 0; i < warmup; i++) {
    body();
  }
  final times = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    body();
    sw.stop();
    times.add(sw.elapsedMicroseconds.toDouble());
  }
  times.sort();
  return times;
}

String _report(String name, List<double> sorted, {String unit = 'us'}) {
  final median = sorted[sorted.length ~/ 2];
  return 'BENCH $name median=${median.toStringAsFixed(1)}$unit '
      'min=${sorted.first.toStringAsFixed(1)}$unit '
      'max=${sorted.last.toStringAsFixed(1)}$unit (n=${sorted.length})';
}

void main() {
  final now = DateTime(2026, 12, 19, 8);

  test('benchmark học thói quen và phát hiện trùng giờ theo số lượng việc', () {
    for (final count in [100, 1000, 5000]) {
      final tasks = _makeTasks(count, now, Random(42));
      late List<Routine> routines;
      late List<TimeConflict> conflicts;
      final learn = _measure(() {
        routines = RoutineEngine.learn(tasks, now);
      });
      final detect = _measure(() {
        conflicts = RoutineEngine.conflicts(tasks, now, routines: routines);
      });
      final suggest = _measure(() {
        HabitEngine.taskSuggestions(HabitInput(now: now, tasks: tasks));
      });
      // ignore: avoid_print
      print(_report('routine_learn n=$count', learn));
      // ignore: avoid_print
      print(_report('routine_conflicts n=$count', detect));
      // ignore: avoid_print
      print(_report('habit_task_suggestions n=$count', suggest));
      // ignore: avoid_print
      print(
        'BENCH result n=$count routines=${routines.length} '
        'conflicts=${conflicts.length}',
      );
      expect(routines, isNotNull);
    }
  });

  test('benchmark kiểm tra từ khóa (LlmGuard) với văn bản cỡ thực tế', () {
    const source =
        'Hóa đơn điện tháng 12 là 450.000 đ, hạn thanh toán 25/12. Vui lòng '
        'thanh toán đúng hạn. Bạn được mời họp nhóm vào 15:00 ngày 22/12 tại '
        'phòng 3. Báo cáo quý cần nộp trước 17h ngày 19/12. Bản nháp đã sẵn sàng.';
    const output =
        'Hóa đơn điện thanh toán 450.000 đ trước 25/12. Họp nhóm lúc 15h '
        'ngày 22/12 tại phòng 3. Nộp báo cáo trước 17h ngày 19/12.';
    const iterations = 10000;
    final times = _measure(() {
      for (var i = 0; i < iterations; i++) {
        LlmGuard.hasOnlySourceWords(output, source);
        LlmGuard.isGrounded(output, source);
      }
    });
    // Trung bình cho 1 lần kiểm tra (cả hai hàm), đơn vị micro giây.
    final perCall = times.map((t) => t / iterations).toList();
    // ignore: avoid_print
    print(_report('llm_guard_per_check', perCall));
    expect(LlmGuard.hasOnlySourceWords(output, source), isTrue);
  });
}
