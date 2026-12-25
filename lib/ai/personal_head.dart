import 'dart:math' as math;
import 'dart:typed_data';

import 'personal_memory.dart';
import 'sentence_model.dart';

typedef Sample = ({String text, String label});

/// Kết quả tự kiểm tra: trên [tested] câu gần nhất, lớp riêng đúng [mine] câu,
/// còn cách đoán có sẵn của app đúng [before] câu.
typedef SelfCheck = ({int tested, int mine, int before});

/// Lớp nhỏ học thêm trên máy cho riêng một người dùng.
///
/// Mạng nơ-ron đi kèm app giữ nguyên và biến câu thành một véc-tơ. Lớp này chỉ
/// học phần chênh lệch so với lớp cuối của mạng, có phạt L2 kéo về 0, nên ít dữ
/// liệu thì gần như không đổi gì.
class PersonalHead {
  PersonalHead._(this._model, this.head, this._delta);

  static const minSamples = 12;

  /// Chọn theo số đo ở `benchmark/personal_benchmark_test.dart`.
  static const _steps = 200;
  static const _rate = 8.0;
  static const _penalty = 0.003;

  final SentenceModel _model;
  final String head;
  final List<Float64List> _delta;

  static Float64List _unit(Float64List x) {
    var sum = 0.0;
    for (final v in x) {
      sum += v * v;
    }
    final norm = math.sqrt(sum);
    return norm == 0 ? x : Float64List.fromList([for (final v in x) v / norm]);
  }

  static List<double> _add(
    List<double> scores,
    Float64List x,
    List<Float64List> delta,
  ) => [
    for (var c = 0; c < scores.length; c++)
      () {
        var sum = scores[c];
        for (var j = 0; j < x.length; j++) {
          sum += delta[c][j] * x[j];
        }
        return sum;
      }(),
  ];

  /// Học 70% câu cũ, đoán thử 30% câu gần nhất. Chỉ được dùng khi đúng nhiều
  /// hơn [before] và đúng ít nhất 60%, để bấm nhầm vài lần không làm app tệ đi.
  static ({PersonalHead? head, SelfCheck? check}) train(
    SentenceModel model,
    String head,
    List<Sample> samples, {
    required String? Function(String text) before,
  }) {
    if (samples.length < minSamples) {
      return (head: null, check: null);
    }
    final cut = (samples.length * 0.7).round();
    final recent = samples.sublist(cut);
    final trial = fit(model, head, samples.sublist(0, cut));
    final check = (
      tested: recent.length,
      mine: recent.where((s) => trial.predict(s.text).label == s.label).length,
      before: recent.where((s) => before(s.text) == s.label).length,
    );
    final better =
        check.mine > check.before && check.mine >= check.tested * 0.6;
    return (head: better ? fit(model, head, samples) : null, check: check);
  }

  static PersonalHead fit(
    SentenceModel model,
    String head,
    List<Sample> samples,
  ) {
    final labels = model.labels[head]!;
    final rows = [
      for (final s in samples)
        if (labels.contains(s.label))
          () {
            final hidden = model.encode(s.text);
            return (
              x: _unit(hidden),
              base: model.scores(hidden, head),
              y: labels.indexOf(s.label),
            );
          }(),
    ];
    final size = model.encode('').length;
    final delta = [for (final _ in labels) Float64List(size)];
    for (var step = 0; step < _steps; step++) {
      final gradient = [for (final _ in labels) Float64List(size)];
      for (final row in rows) {
        final p = SentenceModel.softmax(_add(row.base, row.x, delta));
        for (var c = 0; c < p.length; c++) {
          final error = p[c] - (c == row.y ? 1 : 0);
          if (error.abs() < 1e-4) {
            continue;
          }
          for (var j = 0; j < size; j++) {
            gradient[c][j] += error * row.x[j];
          }
        }
      }
      for (var c = 0; c < delta.length; c++) {
        for (var j = 0; j < size; j++) {
          delta[c][j] -=
              _rate * (gradient[c][j] / rows.length + _penalty * delta[c][j]);
        }
      }
    }
    return PersonalHead._(model, head, delta);
  }

  Guess predict(String text) {
    final hidden = _model.encode(text);
    final p = SentenceModel.softmax(
      _add(_model.scores(hidden, head), _unit(hidden), _delta),
    );
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[best]) {
        best = i;
      }
    }
    return (label: _model.labels[head]![best], confidence: p[best]);
  }
}

/// Nối [PersonalMemory] với [PersonalHead]: học lại khi có câu mới.
class Personalizer {
  Personalizer._();

  static final _cache =
      <String, ({int version, PersonalHead? head, SelfCheck? check})>{};

  static ({int version, PersonalHead? head, SelfCheck? check}) _trained(
    String head,
    String? Function(String text) before,
  ) {
    final version = PersonalMemory.changes.value;
    final cached = _cache[head];
    if (cached != null && cached.version == version) {
      return cached;
    }
    final model = SentenceModel.instance;
    final result = model == null
        ? (head: null, check: null)
        : PersonalHead.train(model, head, [
            for (final lesson in PersonalMemory.lessons(head))
              (text: lesson.text, label: lesson.label),
          ], before: before);
    return _cache[head] = (
      version: version,
      head: result.head,
      check: result.check,
    );
  }

  /// Ý định của câu: lớp riêng nếu đã học đủ tốt, không thì mạng có sẵn.
  static Guess? intent(String text) =>
      _trained(PersonalMemory.intentHead, _plainIntent).head?.predict(text) ??
      SentenceModel.instance?.intent(text);

  static String? _plainIntent(String text) =>
      SentenceModel.instance?.intent(text).label;

  /// Danh mục công việc đã học, `null` khi chưa học đủ hoặc không chắc.
  /// [before] là cách đoán có sẵn, để biết lớp riêng có thật sự hơn không.
  static String? taskCategory(
    String title, {
    required String? Function(String text) before,
  }) {
    final guess = _trained(
      PersonalMemory.taskHead,
      before,
    ).head?.predict(title);
    return guess == null || guess.confidence < SentenceModel.minConfidence
        ? null
        : guess.label;
  }

  static SelfCheck? intentCheck() =>
      _trained(PersonalMemory.intentHead, _plainIntent).check;

  static bool get usesIntentHead =>
      _trained(PersonalMemory.intentHead, _plainIntent).head != null;
}
