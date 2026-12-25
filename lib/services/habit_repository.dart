import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../database/secure_boxes.dart';
import '../database/user_scoped_box.dart';
import 'habit_streak.dart';

/// Một thói quen lặp lại hằng ngày. Tách biệt với công việc đột xuất.
class Habit {
  const Habit({required this.id, required this.name, required this.days});

  final String id;
  final String name;

  /// Các ngày đã hoàn thành, theo khóa `yyyy-MM-dd`.
  final Set<String> days;

  bool isDoneOn(DateTime day) => days.contains(habitDayKey(day));

  int streakOn(DateTime day) => habitCurrentStreak(days, day);
}

/// Lưu thói quen trong hộp Hive mã hóa, riêng cho từng tài khoản. Mỗi thói quen
/// là một mục có khóa là id. Thói quen chưa được đồng bộ lên mạng.
class HabitRepository {
  HabitRepository._();

  /// Box dùng chung cho mọi tài khoản của phiên bản cũ.
  static const _legacyBoxName = 'habits';
  static final _scoped = UserScopedBox('habits');

  /// Danh sách thói quen, sắp theo thời điểm tạo.
  static final ValueNotifier<List<Habit>> habits = ValueNotifier(const []);

  static Box<dynamic> get _box => _scoped.box!;

  static Future<void> switchUser(
    String? userId, {
    required bool canClaimLegacy,
  }) async {
    final legacy = await SecureBoxes.open<dynamic>(_legacyBoxName);
    await _scoped.switchUser(
      userId,
      legacy: legacy,
      canClaimLegacy: canClaimLegacy,
    );
    await legacy.close();
    _publish();
  }

  static Future<void> add(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await _box.put(id, {'name': trimmed, 'days': <String>[]});
    _publish();
  }

  /// Đánh dấu hoặc bỏ đánh dấu một ngày (mặc định là hôm nay).
  static Future<void> toggleDay(String id, DateTime day) async {
    final habit = _find(id);
    if (habit == null) return;
    final days = {...habit.days};
    final key = habitDayKey(day);
    if (!days.remove(key)) days.add(key);
    await _box.put(id, {'name': habit.name, 'days': days.toList()});
    _publish();
  }

  static Future<void> remove(String id) async {
    await _box.delete(id);
    _publish();
  }

  /// Gộp một thói quen từ bản sao lưu. Trả về `true` nếu có gì thay đổi.
  static Future<bool> merge(String id, String name, Set<String> days) async {
    final existing = _find(id);
    final merged = {...?existing?.days, ...days};
    if (existing != null && merged.length == existing.days.length) {
      return false;
    }
    await _box.put(id, {
      'name': existing?.name ?? name,
      'days': merged.toList(),
    });
    _publish();
    return true;
  }

  static Habit? _find(String id) {
    final raw = _box.get(id);
    return raw == null ? null : _fromRaw(id, raw);
  }

  static void _publish() {
    final keys = _box.keys.map((key) => key.toString()).toList()
      ..sort((a, b) => int.parse(a).compareTo(int.parse(b)));
    habits.value = [for (final id in keys) _fromRaw(id, _box.get(id)!)];
  }

  static Habit _fromRaw(String id, Object raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    return Habit(
      id: id,
      name: map['name'] as String? ?? '',
      days: {...((map['days'] as List?) ?? const []).cast<String>()},
    );
  }
}
