import 'package:hive_flutter/hive_flutter.dart';

import '../database/secure_boxes.dart';
import 'suggestion.dart';

/// Ghi nhận phản hồi với gợi ý để ứng dụng tự điều chỉnh: gợi ý đã xử lý
/// không hiện lại, loại gợi ý hay bị bỏ qua sẽ ít xuất hiện hơn.
class SuggestionFeedback {
  SuggestionFeedback._();

  static const _boxName = 'ai_feedback';
  static const maxVisible = 2;

  /// Sau khi phản hồi một loại gợi ý, tạm không hiện loại đó để số liệu kịp
  /// thay đổi theo hành động của người dùng.
  static const cooldown = Duration(days: 3);

  static Box<dynamic> get _box => SecureBoxes.box<dynamic>(_boxName);

  static Future<void> init() async {
    if (!SecureBoxes.isOpen(_boxName)) {
      await SecureBoxes.open<dynamic>(_boxName);
    }
  }

  static bool get _ready => SecureBoxes.isOpen(_boxName);

  static int _count(String key) => (_box.get(key) as int?) ?? 0;

  /// Tỉ lệ được chấp nhận của một loại gợi ý (làm trơn Laplace, bắt đầu 0,5).
  static double score(SuggestionType type) {
    if (!_ready) {
      return 0.5;
    }
    final accepted = _count('accepted:${type.name}');
    final dismissed = _count('dismissed:${type.name}');
    return (accepted + 1) / (accepted + dismissed + 2);
  }

  /// Loại bị bỏ qua liên tục (ít nhất 3 lần, tỉ lệ chấp nhận thấp) thì tắt.
  static bool isMuted(SuggestionType type) {
    if (!_ready) {
      return false;
    }
    return _count('dismissed:${type.name}') >= 3 && score(type) < 0.25;
  }

  static bool isHandled(String id) => _ready && _box.containsKey('seen:$id');

  static bool _inCooldown(SuggestionType type, DateTime now) {
    if (!_ready) {
      return false;
    }
    final last = _box.get('last:${type.name}') as int?;
    return last != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < cooldown;
  }

  /// Lọc và sắp xếp gợi ý cần hiện.
  static List<Suggestion> visible(
    List<Suggestion> suggestions, {
    DateTime? now,
  }) {
    final time = now ?? DateTime.now();
    final items = suggestions
        .where(
          (s) =>
              !isHandled(s.id) &&
              !isMuted(s.type) &&
              !_inCooldown(s.type, time),
        )
        .toList();
    items.sort(
      (a, b) => (b.weight * score(b.type)).compareTo(a.weight * score(a.type)),
    );
    return items.take(maxVisible).toList();
  }

  static List<String> _keysOf(Suggestion suggestion) => [
    'seen:${suggestion.id}',
    'last:${suggestion.type.name}',
    'accepted:${suggestion.type.name}',
    'dismissed:${suggestion.type.name}',
  ];

  /// Chụp lại phản hồi trước khi ghi, để trả về bằng [restore] khi hoàn tác.
  static Future<Map<String, dynamic>> snapshot(Suggestion suggestion) async {
    await init();
    return {for (final key in _keysOf(suggestion)) key: _box.get(key)};
  }

  static Future<void> restore(Map<String, dynamic> before) async {
    await init();
    for (final MapEntry(:key, :value) in before.entries) {
      await (value == null ? _box.delete(key) : _box.put(key, value));
    }
  }

  static Future<void> accept(Suggestion suggestion) =>
      _record(suggestion, 'accepted');

  static Future<void> dismiss(Suggestion suggestion) =>
      _record(suggestion, 'dismissed');

  static Future<void> _record(Suggestion suggestion, String outcome) async {
    await init();
    await _box.put(
      'seen:${suggestion.id}',
      DateTime.now().millisecondsSinceEpoch,
    );
    await _box.put(
      'last:${suggestion.type.name}',
      DateTime.now().millisecondsSinceEpoch,
    );
    final key = '$outcome:${suggestion.type.name}';
    await _box.put(key, _count(key) + 1);
  }

  /// Bật lại mọi loại gợi ý đã bị tắt do bỏ qua nhiều lần.
  static Future<void> reset() async {
    await init();
    await _box.clear();
  }
}
