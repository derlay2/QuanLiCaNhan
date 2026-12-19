import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../ai/health_coach.dart';
import '../database/secure_boxes.dart';
import 'home_widget_service.dart';

class SettingsService {
  SettingsService._();

  static const _boxName = 'app_settings';
  static const _reminderMinutesKey = 'reminder_minutes';
  static const _notificationsEnabledKey = 'notifications_enabled';
  static const _alarmForImportantKey = 'alarm_for_important';
  static const _alarmMinPriorityKey = 'alarm_min_priority';
  static const _guestModeKey = 'guest_mode';
  static const _appLockKey = 'app_lock_enabled';
  static const _monthlyBudgetKey = 'monthly_budget';
  static const _smartSuggestionsKey = 'smart_suggestions';
  static const _healthHeightCmKey = 'health_height_cm';
  static const _healthWeightKgKey = 'health_weight_kg';
  static const _healthAgeKey = 'health_age';
  static const _healthGenderKey = 'health_gender';
  static const _healthGoalKey = 'health_goal';
  static const _healthLevelKey = 'health_level';
  static const _healthDaysPerWeekKey = 'health_days_per_week';
  static const _healthSessionMinutesKey = 'health_session_minutes';
  static const _healthEquipmentKey = 'health_equipment';
  static const _healthMovementLimitKey = 'health_movement_limit';
  static const _focusWorkMinutesKey = 'focus_work_minutes';
  static const _focusRestMinutesKey = 'focus_rest_minutes';
  static const _focusBlockNotificationsKey = 'focus_block_notifications';
  static const _focusDndActiveKey = 'focus_dnd_active';

  /// `true` khi người dùng chọn dùng ứng dụng không cần tài khoản.
  static final ValueNotifier<bool> guestMode = ValueNotifier(false);

  static Box<dynamic> get _box => SecureBoxes.box<dynamic>(_boxName);

  static Future<void> init() async {
    if (!SecureBoxes.isOpen(_boxName)) {
      await SecureBoxes.open<dynamic>(_boxName);
    }
    guestMode.value =
        (_box.get(_guestModeKey, defaultValue: false) as bool?) ?? false;
  }

  static int get reminderMinutes =>
      (_box.get(_reminderMinutesKey, defaultValue: 1440) as int?) ?? 1440;

  static bool get notificationsEnabled =>
      (_box.get(_notificationsEnabledKey, defaultValue: true) as bool?) ?? true;

  /// Đổ chuông như báo thức khi công việc ưu tiên cao đến hạn.
  static bool get alarmForImportant =>
      (_box.get(_alarmForImportantKey, defaultValue: true) as bool?) ?? true;

  /// Mức ưu tiên thấp nhất (theo `TaskPriority.index`) sẽ đổ chuông báo thức.
  static int get alarmMinPriority =>
      (_box.get(_alarmMinPriorityKey, defaultValue: 2) as int?) ?? 2;

  static Future<void> setAlarmMinPriority(int level) async {
    await _box.put(_alarmMinPriorityKey, level);
  }

  static bool isAlarmPriority(int priorityLevel) =>
      alarmForImportant && priorityLevel >= alarmMinPriority;

  static Future<void> setAlarmForImportant(bool enabled) async {
    await _box.put(_alarmForImportantKey, enabled);
  }

  /// Ngân sách chi tiêu mỗi tháng (đồng). 0 là chưa đặt.
  static int get monthlyBudget =>
      (_box.get(_monthlyBudgetKey, defaultValue: 0) as int?) ?? 0;

  static Future<void> setMonthlyBudget(int amount) async {
    await _box.put(_monthlyBudgetKey, amount);
    unawaited(HomeWidgetService.requestRefresh());
  }

  /// Hiện thẻ "Gợi ý cho bạn" dựa trên thói quen sử dụng.
  static bool get smartSuggestions =>
      (_box.get(_smartSuggestionsKey, defaultValue: true) as bool?) ?? true;

  static Future<void> setSmartSuggestions(bool enabled) async {
    await _box.put(_smartSuggestionsKey, enabled);
  }

  static HealthProfile? get healthProfile {
    final height = (_box.get(_healthHeightCmKey) as num?)?.toDouble();
    final weight = (_box.get(_healthWeightKgKey) as num?)?.toDouble();
    final age = _box.get(_healthAgeKey) as int?;
    final genderId = _box.get(_healthGenderKey) as String?;
    if (height == null || weight == null || age == null || genderId == null) {
      return null;
    }

    final gender = HealthGender.values.firstWhere(
      (value) => value.name == genderId,
      orElse: () => HealthGender.undisclosed,
    );
    return HealthProfile(
      heightCm: height,
      weightKg: weight,
      age: age,
      gender: gender,
      goal: _enumValue(
        FitnessGoal.values,
        _box.get(_healthGoalKey) as String?,
        FitnessGoal.general,
      ),
      level: _enumValue(
        FitnessLevel.values,
        _box.get(_healthLevelKey) as String?,
        FitnessLevel.beginner,
      ),
      daysPerWeek: (_box.get(_healthDaysPerWeekKey) as int?) ?? 3,
      sessionMinutes: (_box.get(_healthSessionMinutesKey) as int?) ?? 30,
      equipment: _enumValue(
        ExerciseEquipment.values,
        _box.get(_healthEquipmentKey) as String?,
        ExerciseEquipment.none,
      ),
      movementLimit: _enumValue(
        MovementLimit.values,
        _box.get(_healthMovementLimitKey) as String?,
        MovementLimit.none,
      ),
    );
  }

  static Future<void> saveHealthProfile(HealthProfile profile) async {
    await _box.put(_healthHeightCmKey, profile.heightCm);
    await _box.put(_healthWeightKgKey, profile.weightKg);
    await _box.put(_healthAgeKey, profile.age);
    await _box.put(_healthGenderKey, profile.gender.name);
    await _box.put(_healthGoalKey, profile.goal.name);
    await _box.put(_healthLevelKey, profile.level.name);
    await _box.put(_healthDaysPerWeekKey, profile.daysPerWeek);
    await _box.put(_healthSessionMinutesKey, profile.sessionMinutes);
    await _box.put(_healthEquipmentKey, profile.equipment.name);
    await _box.put(_healthMovementLimitKey, profile.movementLimit.name);
    unawaited(HomeWidgetService.requestRefresh());
  }

  static Future<void> clearHealthProfile() async {
    await _box.delete(_healthHeightCmKey);
    await _box.delete(_healthWeightKgKey);
    await _box.delete(_healthAgeKey);
    await _box.delete(_healthGenderKey);
    await _box.delete(_healthGoalKey);
    await _box.delete(_healthLevelKey);
    await _box.delete(_healthDaysPerWeekKey);
    await _box.delete(_healthSessionMinutesKey);
    await _box.delete(_healthEquipmentKey);
    await _box.delete(_healthMovementLimitKey);
    unawaited(HomeWidgetService.requestRefresh());
  }

  static T _enumValue<T extends Enum>(
    List<T> values,
    String? name,
    T fallback,
  ) {
    return values.firstWhere(
      (value) => value.name == name,
      orElse: () => fallback,
    );
  }

  /// Khóa ứng dụng bằng vân tay hoặc mã khóa máy. Mặc định tắt, người dùng tự bật.
  static bool get appLockEnabled =>
      (_box.get(_appLockKey, defaultValue: false) as bool?) ?? false;

  static Future<void> setAppLockEnabled(bool enabled) async {
    await _box.put(_appLockKey, enabled);
  }

  static Future<void> setGuestMode(bool enabled) async {
    await _box.put(_guestModeKey, enabled);
    guestMode.value = enabled;
  }

  static Future<void> setReminderMinutes(int minutes) async {
    await _box.put(_reminderMinutesKey, minutes);
  }

  static Future<void> setNotificationsEnabled(bool enabled) async {
    await _box.put(_notificationsEnabledKey, enabled);
  }

  /// Thời lượng pha làm việc của chế độ tập trung (phút).
  static int get focusWorkMinutes =>
      (_box.get(_focusWorkMinutesKey, defaultValue: 25) as int?) ?? 25;

  static Future<void> setFocusWorkMinutes(int minutes) async {
    await _box.put(_focusWorkMinutesKey, minutes);
  }

  /// Thời lượng pha nghỉ của chế độ tập trung (phút).
  static int get focusRestMinutes =>
      (_box.get(_focusRestMinutesKey, defaultValue: 5) as int?) ?? 5;

  static Future<void> setFocusRestMinutes(int minutes) async {
    await _box.put(_focusRestMinutesKey, minutes);
  }

  /// Bật "Không làm phiền" trong pha làm việc để chặn thông báo.
  static bool get focusBlockNotifications =>
      (_box.get(_focusBlockNotificationsKey, defaultValue: true) as bool?) ??
      true;

  static Future<void> setFocusBlockNotifications(bool enabled) async {
    await _box.put(_focusBlockNotificationsKey, enabled);
  }

  /// Ghi nhớ rằng app đã bật "Không làm phiền", để khôi phục nếu app bị đóng giữa chừng.
  static bool get focusDndActive =>
      (_box.get(_focusDndActiveKey, defaultValue: false) as bool?) ?? false;

  static Future<void> setFocusDndActive(bool active) async {
    await _box.put(_focusDndActiveKey, active);
  }
}
