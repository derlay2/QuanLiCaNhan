import 'dart:math' as math;

import '../models/task_model.dart';
import '../utils/task_options.dart';
import 'personal_memory.dart';

/// Khả năng một việc bị trễ hạn, kèm lý do đọc được.
typedef LateRisk = ({double probability, String reason});

/// Dự đoán việc nào dễ trễ hạn, học ngay trên máy từ lịch sử của chính người
/// dùng bằng hồi quy logistic. Không có trọng số viết sẵn: mỗi người một bộ.
///
/// Mô hình tự kiểm tra trước khi được dùng: học 70% việc cũ, đoán 30% việc gần
/// nhất. Nếu không đoán tốt hơn việc lấy tỉ lệ trễ trung bình thì [train] trả
/// về `null` và app không hiện dự đoán nào.
class LateRiskModel {
  LateRiskModel._(this._weights, this._samples, this._busy, this.check);

  static const minSamples = 24;

  /// Từ mức này thì đáng nhắc người dùng.
  static const warnFrom = 0.6;
  static const _minPerClass = 6;
  static const _maxSamples = 400;

  final List<double> _weights;
  final List<_Sample> _samples;

  /// Số việc của từng ngày, tính một lần khi học.
  final Map<DateTime, int> _busy;

  /// Kết quả tự kiểm tra trên những việc gần nhất.
  final ({int correct, int tested}) check;

  /// Những kiểu việc làm tăng khả năng trễ, mạnh nhất trước.
  List<String> get patterns {
    final risky = [
      for (var i = 1; i < _weights.length; i++)
        if (_weights[i] > 0.3) i,
    ]..sort((a, b) => _weights[b].compareTo(_weights[a]));
    return [
      for (final i in risky)
        () {
          final alike = _samples.where((s) => s.features[i] > 0);
          final late = alike.where((s) => s.late).length;
          final group = i < _firstCategory
              ? ''
              : _categories[i - _firstCategory];
          return '$late/${alike.length} ${_describe(i, group)} bị trễ';
        }(),
    ];
  }

  /// Vị trí của danh mục đầu tiên trong [_features].
  static const _firstCategory = 9;

  static LateRiskModel? train(List<TaskModel> tasks, DateTime now) {
    final busy = _tasksPerDay(tasks);
    final forgotten = PersonalMemory.forgottenAt(PersonalMemory.lateTopic);
    var samples = <_Sample>[
      for (final task in tasks)
        if (forgotten == null || task.createdAt.isAfter(forgotten))
          if (_wasLate(task, now) case final late?)
            _Sample(task.dueDate!, _features(task, busy), late),
    ]..sort((a, b) => a.due.compareTo(b.due));
    if (samples.length > _maxSamples) {
      samples = samples.sublist(samples.length - _maxSamples);
    }
    final lateCount = samples.where((s) => s.late).length;
    if (samples.length < minSamples ||
        lateCount < _minPerClass ||
        samples.length - lateCount < _minPerClass) {
      return null;
    }

    final cut = (samples.length * 0.7).round();
    final past = samples.sublist(0, cut);
    final recent = samples.sublist(cut);
    final trial = _fit(past);
    final average = past.where((s) => s.late).length / past.length;
    double error(double Function(_Sample) predict) =>
        recent
            .map((s) => math.pow(predict(s) - (s.late ? 1 : 0), 2).toDouble())
            .reduce((a, b) => a + b) /
        recent.length;
    if (error((s) => _predict(trial, s.features)) >=
        error((_) => average) * 0.95) {
      return null;
    }
    final correct = recent
        .where((s) => (_predict(trial, s.features) >= 0.5) == s.late)
        .length;
    return LateRiskModel._(_fit(samples), samples, busy, (
      correct: correct,
      tested: recent.length,
    ));
  }

  /// `null` khi việc đã xong hoặc không có hạn.
  LateRisk? riskOf(TaskModel task) {
    if (task.isCompleted || task.dueDate == null) {
      return null;
    }
    final features = _features(task, _busy);
    var strongest = -1;
    for (var i = 1; i < features.length; i++) {
      if (features[i] > 0 &&
          _weights[i] > 0.1 &&
          (strongest == -1 || _weights[i] > _weights[strongest])) {
        strongest = i;
      }
    }
    final alike = strongest == -1
        ? _samples
        : _samples.where((s) => s.features[strongest] > 0).toList();
    final late = alike.where((s) => s.late).length;
    final what = strongest == -1
        ? 'việc'
        : _describe(strongest, task.categoryId);
    return (
      probability: _predict(_weights, features),
      reason: '$late/${alike.length} $what trước đây bị trễ',
    );
  }

  /// `null` khi chưa biết kết quả: chưa tới hạn hoặc không có hạn.
  static bool? _wasLate(TaskModel task, DateTime now) {
    final due = task.dueDate;
    if (due == null) {
      return null;
    }
    final done = task.completedAt;
    if (task.isCompleted) {
      return done?.isAfter(due);
    }
    return now.difference(due) > const Duration(days: 1) ? true : null;
  }

  static final _categories = [for (final c in taskCategories) c.id];

  static Map<DateTime, int> _tasksPerDay(List<TaskModel> tasks) {
    final result = <DateTime, int>{};
    for (final task in tasks) {
      if (task.dueDate case final due?) {
        result.update(_day(due), (v) => v + 1, ifAbsent: () => 1);
      }
    }
    return result;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Phần tử đầu là hằng số; còn lại là các đặc điểm có hoặc không.
  static List<double> _features(TaskModel task, Map<DateTime, int> busy) {
    final due = task.dueDate!;
    final lead = due.difference(task.createdAt);
    double on(bool value) => value ? 1 : 0;
    return [
      1,
      on(due.weekday >= DateTime.saturday),
      on(due.hour < 12),
      on(due.hour >= 18),
      on(task.priorityLevel >= 2),
      on(task.priorityLevel <= 0),
      on(lead < const Duration(days: 1)),
      on(lead > const Duration(days: 7)),
      on((busy[_day(due)] ?? 0) >= 4),
      for (final id in _categories) on(task.categoryId == id),
    ];
  }

  static String _describe(int index, String categoryId) => switch (index) {
    1 => 'việc hẹn cuối tuần',
    2 => 'việc hẹn buổi sáng',
    3 => 'việc hẹn buổi tối',
    4 => 'việc ưu tiên cao',
    5 => 'việc ưu tiên thấp',
    6 => 'việc đặt sát giờ',
    7 => 'việc đặt trước hơn một tuần',
    8 => 'việc rơi vào ngày có từ 4 việc',
    _ => 'việc nhóm ${categoryFor(categoryId).label}',
  };

  static double _predict(List<double> w, List<double> x) {
    var z = 0.0;
    for (var i = 0; i < w.length; i++) {
      z += w[i] * x[i];
    }
    return 1 / (1 + math.exp(-z));
  }

  /// Hạ dốc có phạt L2, để ít dữ liệu thì trọng số ở gần 0.
  static List<double> _fit(List<_Sample> samples) {
    final w = List<double>.filled(samples.first.features.length, 0);
    for (var step = 0; step < 400; step++) {
      final gradient = List<double>.filled(w.length, 0);
      for (final s in samples) {
        final error = _predict(w, s.features) - (s.late ? 1 : 0);
        for (var i = 0; i < w.length; i++) {
          gradient[i] += error * s.features[i];
        }
      }
      for (var i = 0; i < w.length; i++) {
        final penalty = i == 0 ? 0 : w[i];
        w[i] -= 0.5 * (gradient[i] + penalty) / samples.length;
      }
    }
    return w;
  }
}

class _Sample {
  const _Sample(this.due, this.features, this.late);

  final DateTime due;
  final List<double> features;
  final bool late;
}
