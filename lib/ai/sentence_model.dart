import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/vietnamese_text.dart';

/// Một nhãn mô hình đoán, kèm độ chắc chắn từ 0 đến 1.
typedef Guess = ({String label, double confidence});

/// Mạng nơ-ron nhỏ hiểu câu tiếng Việt, tự huấn luyện (xem `ml/README.md`) và
/// đi kèm app, nên chạy được khi không có mạng.
///
/// Mô hình chỉ đoán ý định và danh mục. Số tiền, ngày giờ vẫn do luật đọc, và
/// mọi thay đổi dữ liệu từ trợ lý vẫn chờ người dùng xác nhận.
class SentenceModel {
  SentenceModel._(
    this._buckets,
    this._dim,
    this._scale,
    this._table,
    this._layers,
    this.labels,
    this._tell,
  );

  /// Đọc tệp do `ml/huan_luyen.py` xuất ra: tiêu đề JSON, bảng véc-tơ int8 rồi
  /// tới các lớp float32.
  factory SentenceModel.fromBytes(ByteData data) {
    final headLength = data.getUint32(0, Endian.little);
    final base = data.offsetInBytes;
    final head =
        jsonDecode(utf8.decode(data.buffer.asUint8List(base + 4, headLength)))
            as Map<String, dynamic>;
    final buckets = head['buckets'] as int;
    final dim = head['dim'] as int;
    final hidden = head['hidden'] as int;
    final labels = {
      for (final e in (head['heads'] as Map<String, dynamic>).entries)
        e.key: (e.value as List).cast<String>(),
    };
    var offset = 4 + headLength;
    final table = data.buffer.asInt8List(base + offset, buckets * dim);
    offset += buckets * dim;

    final layers = <String, Float32List>{};
    for (final name in (head['layers'] as List).cast<String>()) {
      final length = switch (name) {
        'W' => dim * hidden,
        'b' => hidden,
        _ when name.startsWith('W_') =>
          hidden * labels[name.substring(2)]!.length,
        _ => labels[name.substring(2)]!.length,
      };
      final layer = Float32List(length);
      for (var i = 0; i < length; i++) {
        layer[i] = data.getFloat32(offset, Endian.little);
        offset += 4;
      }
      layers[name] = layer;
    }
    return SentenceModel._(
      buckets,
      dim,
      (head['scale'] as num).toDouble(),
      table,
      layers,
      labels,
      head['tell'] is Map
          ? (
              weights: data.buffer.asInt8List(base + offset, buckets),
              scale: (head['tell']['scale'] as num).toDouble(),
              bias: (head['tell']['bias'] as num).toDouble(),
            )
          : null,
    );
  }

  static const asset = 'assets/models/hieu_cau.bin';

  /// Dưới mức này thì coi như không biết, để luật cũ quyết định.
  static const minConfidence = 0.6;

  /// Từ mức này thì coi là câu kể hoặc bảo đừng làm. Đo ở `ml/ket_qua.json`.
  static const tellFrom = 0.7;

  /// `null` khi chưa nạp hoặc nạp lỗi. Khi đó app chạy bằng luật như trước.
  static SentenceModel? instance;

  static Future<void> load() async {
    try {
      instance = SentenceModel.fromBytes(await rootBundle.load(asset));
    } catch (e) {
      debugPrint('Không nạp được mô hình hiểu câu: $e');
    }
  }

  final int _buckets;
  final int _dim;
  final double _scale;
  final Int8List _table;
  final Map<String, Float32List> _layers;
  final ({Int8List weights, double scale, double bias})? _tell;

  /// Các nhãn của từng đầu ra: `intent`, `expense`, `task`.
  final Map<String, List<String>> labels;

  static final _token = RegExp(r'\p{L}+|[0-9]+', unicode: true);

  int _hash(String text) {
    var h = 0x811C9DC5;
    for (final byte in utf8.encode(text)) {
      h = ((h ^ byte) * 0x01000193) & 0xFFFFFFFF;
    }
    return h % _buckets;
  }

  /// Phải giống hệt `ml/dac_trung.py`.
  List<int> _features(String text) {
    final words = [
      for (final m in _token.allMatches(text.toLowerCase()))
        m.group(0)!.startsWith(RegExp('[0-9]')) ? '0' : m.group(0)!,
    ];
    final plain = words.map(foldVietnamese).toList();
    final result = <int>[];
    for (var i = 0; i < words.length; i++) {
      result
        ..add(_hash('w:${words[i]}'))
        ..add(_hash('f:${plain[i]}'));
      final padded = '<${plain[i]}>';
      for (var j = 0; j + 3 <= padded.length; j++) {
        result.add(_hash('c:${padded.substring(j, j + 3)}'));
      }
    }
    for (var i = 0; i + 1 < words.length; i++) {
      result
        ..add(_hash('b:${words[i]} ${words[i + 1]}'))
        ..add(_hash('g:${plain[i]} ${plain[i + 1]}'));
    }
    return result;
  }

  static Float64List _multiply(Float64List x, Float32List w, Float32List b) {
    final out = Float64List(b.length);
    for (var j = 0; j < b.length; j++) {
      out[j] = b[j];
    }
    for (var i = 0; i < x.length; i++) {
      if (x[i] == 0) {
        continue;
      }
      for (var j = 0; j < b.length; j++) {
        out[j] += x[i] * w[i * b.length + j];
      }
    }
    return out;
  }

  /// Véc-tơ của câu ở lớp ẩn, dùng chung cho mọi đầu ra.
  Float64List encode(String text) {
    final features = _features(text);
    final sum = Float64List(_dim);
    for (final row in features) {
      for (var j = 0; j < _dim; j++) {
        sum[j] += _table[row * _dim + j];
      }
    }
    if (features.isNotEmpty) {
      final factor = _scale / math.sqrt(features.length);
      for (var j = 0; j < _dim; j++) {
        sum[j] *= factor;
      }
    }
    final hidden = _multiply(sum, _layers['W']!, _layers['b']!);
    for (var j = 0; j < hidden.length; j++) {
      hidden[j] = math.max(hidden[j], 0);
    }
    return hidden;
  }

  /// Điểm của mọi nhãn ở đầu ra [head], trước khi đổi thành xác suất.
  List<double> scores(Float64List encoded, String head) =>
      _multiply(encoded, _layers['W_$head']!, _layers['b_$head']!);

  static List<double> softmax(List<double> scores) {
    final top = scores.reduce(math.max);
    final exp = [for (final v in scores) math.exp(v - top)];
    final total = exp.reduce((a, b) => a + b);
    return [for (final v in exp) v / total];
  }

  /// Xác suất của mọi nhãn ở đầu ra [head].
  List<double> probabilities(String text, String head) =>
      softmax(scores(encode(text), head));

  Guess _best(String text, String head) {
    final p = probabilities(text, head);
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[best]) {
        best = i;
      }
    }
    return (label: labels[head]![best], confidence: p[best]);
  }

  /// Xác suất câu chỉ kể ("hôm nay kẹt xe quá") hoặc bảo đừng làm ("khoan bỏ họp
  /// nhóm"), chứ không nhờ thêm, dời, hủy hay ghi tiền.
  double tellProbability(String text) {
    final tell = _tell;
    final features = _features(text);
    if (tell == null || features.isEmpty) {
      return 0;
    }
    var sum = 0;
    for (final feature in features) {
      sum += tell.weights[feature];
    }
    final score = sum * tell.scale / math.sqrt(features.length) + tell.bias;
    return 1 / (1 + math.exp(-score));
  }

  static bool isTelling(String text) =>
      (instance?.tellProbability(text) ?? 0) >= tellFrom;

  Guess intent(String text) => _best(text, 'intent');

  /// Danh mục chi tiêu, `null` khi mô hình không đủ chắc.
  static String? expenseCategory(String note) => _sure(note, 'expense');

  /// Danh mục công việc, `null` khi mô hình không đủ chắc.
  static String? taskCategory(String title) => _sure(title, 'task');

  static String? _sure(String text, String head) {
    if (!_token.hasMatch(text.toLowerCase())) {
      return null;
    }
    final guess = instance?._best(text, head);
    return guess == null || guess.confidence < minConfidence
        ? null
        : guess.label;
  }
}
