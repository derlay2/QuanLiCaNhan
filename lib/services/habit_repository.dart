import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../database/secure_boxes.dart';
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

/// Lưu thói quen trong hộp Hive mã hóa. Mỗi thói quen là một mục có khóa là id.
class HabitRepository {
  HabitRepository._();

  static const _boxName = 'habits';

  /// Danh sách thói quen, sắp theo thời điểm tạo.
  static final ValueNotifier<List<Habit>> habits = ValueNotifier(const []);

  static Box<dynamic> get _box => SecureBoxes.box<dynamic>(_boxName);

  static Future<void> init() async {
    if (!SecureBoxes.isOpen(_boxName)) {
      await SecureBoxes.open<dynamic>(_boxName);
    }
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
