import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../database/user_scoped_box.dart';
import '../utils/vietnamese_text.dart';

/// Một câu người dùng đã cho biết đáp án đúng.
class Lesson {
  const Lesson({
    required this.text,
    required this.label,
    required this.at,
    required this.corrected,
  });

  final String text;
  final String label;
  final DateTime at;

  /// `true` khi người dùng sửa app, `false` khi chỉ xác nhận app hiểu đúng.
  final bool corrected;
}

/// Những điều app học từ lần người dùng sửa hoặc xác nhận. Nằm trong box mã hóa
/// riêng của từng tài khoản, chỉ ở trên máy này, không đồng bộ lên mạng.
class PersonalMemory {
  PersonalMemory._();

  static const intentHead = 'intent';
  static const taskHead = 'task';

  /// Số lần người dùng không muốn ghi tiền cho một kiểu việc.
  static const moneyHead = 'money';
  static const _maxPerHead = 200;
  static const _maxLength = 200;

  static final _scoped = UserScopedBox('learned');

  /// Tăng mỗi khi có điều mới học hoặc bị quên.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static Future<void> switchUser(String? userId) async {
    await _scoped.switchUser(userId);
    changes.value++;
  }

  static final _number = RegExp(r'\d[\d.,]*');

  /// Hai câu chỉ khác dấu tiếng Việt hoặc con số được coi là một.
  static String _key(String head, String text) =>
      'lesson:$head:${foldVietnamese(text).replaceAll(_number, '0')}';

  static Lesson? _read(dynamic value) => value is Map
      ? Lesson(
          text: value['text'] as String,
          label: value['label'] as String,
          at: DateTime.fromMillisecondsSinceEpoch(value['at'] as int),
          corrected: value['corrected'] as bool,
        )
      : null;

  /// Cũ nhất trước.
  static List<Lesson> lessons(String head) {
    final box = _scoped.box;
    if (box == null) {
      return const [];
    }
    return [
      for (final key in box.keys)
        if (key.toString().startsWith('lesson:$head:')) ?_read(box.get(key)),
    ]..sort((a, b) => a.at.compareTo(b.at));
  }

  static Future<void> learn(
    String head,
    String text,
    String label, {
    required bool corrected,
    DateTime? now,
  }) async {
    final box = _scoped.box;
    final trimmed = text.trim();
    if (box == null || trimmed.isEmpty || trimmed.length > _maxLength) {
      return;
    }
    final key = _key(head, trimmed);
    final old = _read(box.get(key));
    await box.put(key, {
      'text': trimmed,
      'label': label,
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'corrected': corrected || (old?.label == label && old!.corrected),
    });
    final all = lessons(head);
    for (final extra in all.take(math.max(0, all.length - _maxPerHead))) {
      await box.delete(_key(head, extra.text));
    }
    changes.value++;
  }

  /// Đáp án người dùng đã sửa cho đúng câu này, `null` khi chưa từng sửa.
  static String? correction(String head, String text) {
    final lesson = _read(_scoped.box?.get(_key(head, text)));
    return lesson != null && lesson.corrected ? lesson.label : null;
  }

  static Future<void> removeLesson(String head, Lesson lesson) async {
    await _scoped.box?.delete(_key(head, lesson.text));
    changes.value++;
  }

  /// Điều đang nhớ cho đúng câu này, để trả lại bằng [putBack].
  static Lesson? lessonOf(String head, String text) =>
      _read(_scoped.box?.get(_key(head, text.trim())));

  /// Đưa điều nhớ của [text] về như [before]; `null` là chưa từng nhớ.
  static Future<void> putBack(String head, String text, Lesson? before) async {
    final key = _key(head, text.trim());
    if (before == null) {
      await _scoped.box?.delete(key);
    } else {
      await _scoped.box?.put(key, {
        'text': before.text,
        'label': before.label,
        'at': before.at.millisecondsSinceEpoch,
        'corrected': before.corrected,
      });
    }
    changes.value++;
  }

  // --- Quên điều học từ lịch sử ---------------------------------------------

  static String wordTopic(String foldedWord) => 'word:$foldedWord';
  static String routineTopic(String title) =>
      'routine:${foldVietnamese(title)}';
  static const lateTopic = 'late';
  static String fixedCostTopic(String key) => 'fixed:$key';

  /// Không học [topic] từ dữ liệu có trước lúc này nữa. Dữ liệu gốc còn nguyên,
  /// và app học lại từ những gì ghi sau đó.
  static Future<void> forget(String topic, {DateTime? now}) async {
    await _scoped.box?.put(
      'forget:$topic',
      (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
    changes.value++;
  }

  /// Bỏ lệnh quên: dữ liệu cũ của [topic] được dùng lại.
  static Future<void> remember(String topic) async {
    await _scoped.box?.delete('forget:$topic');
    changes.value++;
  }

  static DateTime? forgottenAt(String topic) {
    final at = _scoped.box?.get('forget:$topic') as int?;
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  // --- Việc xong ngoài trang chính, chờ hỏi ghi tiền ------------------------

  static const _waitingKey = 'waiting_for_money';

  /// Mã các việc hoàn thành từ thông báo hoặc màn hình báo thức, cũ nhất trước.
  static List<String> waitingForMoney() =>
      (_scoped.box?.get(_waitingKey) as List?)?.cast<String>() ?? const [];

  static Future<void> askMoneyLater(String taskId) async =>
      _scoped.box?.put(_waitingKey, {...waitingForMoney(), taskId}.toList());

  static Future<void> doneAskingMoney(String taskId) async => _scoped.box?.put(
    _waitingKey,
    waitingForMoney().where((id) => id != taskId).toList(),
  );
}
