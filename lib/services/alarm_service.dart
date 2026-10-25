import 'dart:convert';

import 'package:alarm/alarm.dart';

import '../utils/task_options.dart';

/// Dữ liệu đi kèm một báo thức, lưu trong `AlarmSettings.payload`.
class AlarmPayload {
  const AlarmPayload({this.taskId, this.priority = TaskPriority.high});

  final String? taskId;
  final TaskPriority priority;

  String encode() => jsonEncode({'taskId': taskId, 'priority': priority.index});

  static AlarmPayload decode(String? payload) {
    if (payload == null || payload.isEmpty) {
      return const AlarmPayload();
    }
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      return AlarmPayload(
        taskId: data['taskId'] as String?,
        priority: priorityFor((data['priority'] as int?) ?? 2),
      );
    } on FormatException {
      // Báo thức tạo từ phiên bản cũ chỉ lưu id công việc.
      return AlarmPayload(taskId: payload);
    }
  }
}

/// Báo thức cho công việc quan trọng. Chuông được phát bởi một foreground
/// service nên kêu liên tục cho tới khi người dùng tắt, kể cả khi màn hình
/// được mở hay ứng dụng đã bị đóng.
class AlarmService {
  AlarmService._();

  static const snoozeDuration = Duration(minutes: 5);
  static const testAlarmId = 999999003;

  static Future<void> init() => Alarm.init();

  /// Các báo thức đang đổ chuông.
  static Stream<Set<AlarmSettings>> get ringing =>
      Alarm.ringing.map((alarmSet) => alarmSet.alarms);

  static Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    String? taskId,
    TaskPriority priority = TaskPriority.high,
  }) async {
    // Không ghi đè báo thức đang kêu, để việc lên lịch lại khi mở ứng dụng
    // không làm tắt chuông.
    if (await Alarm.isRinging(id)) {
      return;
    }

    await Alarm.set(
      alarmSettings: AlarmSettings(
        id: id,
        dateTime: at,
        // null: dùng âm báo thức mặc định của thiết bị.
        assetAudioPath: null,
        loopAudio: true,
        vibrate: true,
        volumeSettings: const VolumeSettings.fixed(),
        androidFullScreenIntent: true,
        // Tiếp tục đổ chuông kể cả khi người dùng vuốt tắt ứng dụng.
        androidStopAlarmOnTermination: false,
        warningNotificationOnKill: false,
        notificationSettings: NotificationSettings(
          title: title,
          body: body,
          stopButton: 'Tắt báo thức',
        ),
        payload: AlarmPayload(taskId: taskId, priority: priority).encode(),
      ),
    );
  }

  /// Hủy báo thức đã hẹn. Báo thức đang kêu được giữ nguyên, chỉ người dùng
  /// mới tắt được bằng [stop].
  static Future<void> cancel(int id) async {
    if (await Alarm.isRinging(id)) {
      return;
    }
    await Alarm.stop(id);
  }

  static Future<void> cancelAll() async {
    for (final alarm in await Alarm.getAlarms()) {
      await cancel(alarm.id);
    }
  }

  static Future<void> stop(int id) => Alarm.stop(id);

  static Future<void> snooze(AlarmSettings alarm) async {
    await Alarm.stop(alarm.id);
    await Alarm.set(
      alarmSettings: alarm.copyWith(
        dateTime: DateTime.now().add(snoozeDuration),
      ),
    );
  }

  static Future<void> scheduleTest(Duration delay, TaskPriority priority) =>
      schedule(
        id: testAlarmId,
        at: DateTime.now().add(delay),
        title: 'Báo thức thử',
        body: 'Báo thức mức ưu tiên ${priority.label}',
        priority: priority,
      );
}
