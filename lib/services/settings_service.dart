import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../ai/health_coach.dart';
import '../database/secure_boxes.dart';
import '../database/user_scoped_box.dart';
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
  static const _assignmentNameKey = 'assignment_name';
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

  /// Ngân sách và hồ sơ sức khỏe là dữ liệu của người, không phải của máy, nên
  /// nằm trong box riêng theo tài khoản. Chúng chưa được đồng bộ lên mạng (có
  /// trong tệp sao lưu), vì vậy đăng xuất chỉ đóng box lại chứ không xóa.
  static const _personalKeys = [
    _monthlyBudgetKey,
    _healthHeightCmKey,
    _healthWeightKgKey,
    _healthAgeKey,
    _healthGenderKey,
    _healthGoalKey,
    _healthLevelKey,
    _healthDaysPerWeekKey,
    _healthSessionMinutesKey,
    _healthEquipmentKey,
    _healthMovementLimitKey,
  ];
  static final _personal = UserScopedBox('personal');

  static Box<dynamic>? get _personalBox => _personal.box;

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

  /// Chuyển ngân sách và hồ sơ sức khỏe sang của [userId] (`null` là khách).
  static Future<void> switchUser(String? userId) async {
    await _personal.switchUser(
      userId,
      legacy: _box,
      legacyKeys: _personalKeys,
      canClaimLegacy: userId != null || guestMode.value,
    );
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
      (_personalBox?.get(_monthlyBudgetKey) as int?) ?? 0;

  static Future<void> setMonthlyBudget(int amount) async {
    await _personalBox?.put(_monthlyBudgetKey, amount);
    unawaited(HomeWidgetService.requestRefresh());
  }

  /// Hiện thẻ "Gợi ý cho bạn" dựa trên thói quen sử dụng.
  static bool get smartSuggestions =>
      (_box.get(_smartSuggestionsKey, defaultValue: true) as bool?) ?? true;

  /// Tên người dùng đã chọn khi đọc ảnh phân công, để lần sau đề xuất sẵn. Chỉ
  /// nằm trên máy, riêng cho từng tài khoản.
  static String get assignmentName =>
      _personalBox?.get(_assignmentNameKey) as String? ?? '';

  static Future<void> setAssignmentName(String name) async {
    await _personalBox?.put(_assignmentNameKey, name);
  }

  static Future<void> setSmartSuggestions(bool enabled) async {
    await _box.put(_smartSuggestionsKey, enabled);
  }

  static HealthProfile? get healthProfile {
    final box = _personalBox;
    if (box == null) {
      return null;
    }
    final height = (box.get(_healthHeightCmKey) as num?)?.toDouble();
    final weight = (box.get(_healthWeightKgKey) as num?)?.toDouble();
    final age = box.get(_healthAgeKey) as int?;
    final genderId = box.get(_healthGenderKey) as String?;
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
        box.get(_healthGoalKey) as String?,
        FitnessGoal.general,
      ),
      level: _enumValue(
        FitnessLevel.values,
        box.get(_healthLevelKey) as String?,
        FitnessLevel.beginner,
      ),
      daysPerWeek: (box.get(_healthDaysPerWeekKey) as int?) ?? 3,
      sessionMinutes: (box.get(_healthSessionMinutesKey) as int?) ?? 30,
      equipment: _enumValue(
        ExerciseEquipment.values,
        box.get(_healthEquipmentKey) as String?,
        ExerciseEquipment.none,
      ),
      movementLimit: _enumValue(
        MovementLimit.values,
        box.get(_healthMovementLimitKey) as String?,
        MovementLimit.none,
      ),
    );
  }

  static Future<void> saveHealthProfile(HealthProfile profile) async {
    await _personalBox?.put(_healthHeightCmKey, profile.heightCm);
    await _personalBox?.put(_healthWeightKgKey, profile.weightKg);
    await _personalBox?.put(_healthAgeKey, profile.age);
    await _personalBox?.put(_healthGenderKey, profile.gender.name);
    await _personalBox?.put(_healthGoalKey, profile.goal.name);
    await _personalBox?.put(_healthLevelKey, profile.level.name);
    await _personalBox?.put(_healthDaysPerWeekKey, profile.daysPerWeek);
    await _personalBox?.put(_healthSessionMinutesKey, profile.sessionMinutes);
    await _personalBox?.put(_healthEquipmentKey, profile.equipment.name);
    await _personalBox?.put(
      _healthMovementLimitKey,
      profile.movementLimit.name,
    );
    unawaited(HomeWidgetService.requestRefresh());
  }

  static Future<void> clearHealthProfile() async {
    for (final key in _personalKeys) {
      if (key != _monthlyBudgetKey) {
        await _personalBox?.delete(key);
      }
    }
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
    unawaited(HomeWidgetService.requestRefresh());
  }

  /// Mã SHA-256 của tệp model đã kiểm tra xong, để không tính lại mỗi lần mở app.
  static String? get verifiedModelSha256 =>
      _box.get('verified_model_sha256') as String?;

  /// Địa chỉ đã dùng để tải model đang có trên máy.
  static String? get modelUrl => _box.get('model_url') as String?;

  static Future<void> setModelUrl(String value) => _box.put('model_url', value);

  static Future<void> setVerifiedModelSha256(String value) =>
      _box.put('verified_model_sha256', value);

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
