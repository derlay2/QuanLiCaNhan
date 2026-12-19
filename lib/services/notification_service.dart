import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../database/local_db.dart';
import '../models/task_model.dart';
import '../utils/app_log.dart';
import '../utils/task_options.dart';
import 'alarm_service.dart';
import 'settings_service.dart';

/// Nút "Hoàn thành" trên thông báo công việc.
const completeTaskActionId = 'complete_task';

/// Nhận bấm nút khi app đang đóng hoặc chạy nền. Chạy trong isolate riêng,
/// nên không đụng tới Hive: chỉ ghi yêu cầu vào tệp, app xử lý khi mở lại.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationResponse(NotificationResponse response) =>
    NotificationService.recordCompletion(response);

class NotificationService {
  NotificationService._();

  static const _pendingFileName = 'pending_task_completions.txt';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static String _userNamespace = 'guest';

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
        'task_deadlines_v2',
        'Nhắc hạn công việc',
        channelDescription: 'Nhắc trước hạn, đúng hạn và khi công việc quá hạn',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        actions: [
          AndroidNotificationAction(
            completeTaskActionId,
            'Hoàn thành',
            cancelNotification: true,
          ),
        ],
      );

  static const DarwinNotificationDetails _iosDetails =
      DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: _androidDetails,
    iOS: _iosDetails,
  );

  static bool _isAlarmTask(TaskModel task) =>
      task.useAlarm ?? SettingsService.isAlarmPriority(task.priorityLevel);

  static Future<void> init() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        unawaited(_onForegroundResponse(response));
      },
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationResponse,
    );
    // Kênh cũ có thể đã bị hệ thống lưu với mức ưu tiên thấp; Android không
    // cho đổi cài đặt kênh đã tạo nên chuyển sang kênh mới.
    await _android?.deleteNotificationChannel('task_deadlines');
    // Báo thức giờ do AlarmService đảm nhận.
    await _android?.deleteNotificationChannel('task_alarms');
    await requestPermissions();
  }

  /// Trả về `true` nếu quyền được cấp, `false` nếu bị từ chối và `null` khi
  /// nền tảng hiện tại không hỗ trợ kiểm tra.
  static Future<bool?> requestPermissions() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return android.requestNotificationsPermission();
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return ios?.requestPermissions(alert: true, badge: true, sound: true);
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Dùng báo thức chính xác khi được phép; nếu không Android có thể hoãn
  /// thông báo rất lâu (đặc biệt trên máy có chế độ tiết kiệm pin mạnh).
  static Future<AndroidScheduleMode> _scheduleMode() async {
    final canExact = await _android?.canScheduleExactNotifications() ?? false;
    return canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  static Future<bool?> canScheduleExact() async =>
      _android?.canScheduleExactNotifications();

  static Future<bool?> requestExactAlarmPermission() async =>
      _android?.requestExactAlarmsPermission();

  static Future<bool?> requestFullScreenPermission() async =>
      _android?.requestFullScreenIntentPermission();

  static Future<int> pendingCount() async =>
      (await _plugin.pendingNotificationRequests()).length;

  static const _focusNotificationId = 999999010;
  static const AndroidNotificationDetails _focusAndroidDetails =
      AndroidNotificationDetails(
        'focus_timer',
        'Chế độ tập trung',
        channelDescription: 'Báo khi hết giờ làm việc hoặc hết giờ nghỉ',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
      );

  /// Báo khi chế độ tập trung chuyển pha. Không đi qua lịch nhắc công việc.
  static Future<void> showFocusPhaseEnded({
    required bool workEnded,
    required int restMinutes,
  }) => _plugin.show(
    _focusNotificationId,
    workEnded ? 'Hết giờ làm việc' : 'Hết giờ nghỉ',
    workEnded
        ? 'Nghỉ $restMinutes phút nhé.'
        : 'Bắt đầu phiên làm việc tiếp theo.',
    const NotificationDetails(android: _focusAndroidDetails, iOS: _iosDetails),
  );

  static const _testNotificationId = 999999001;
  static const _testScheduledNotificationId = 999999002;
  static Future<void> scheduleTestAlarm(
    Duration delay,
    TaskPriority priority,
  ) => AlarmService.scheduleTest(delay, priority);

  static Future<void> showTest() async {
    await _plugin.show(
      _testNotificationId,
      'Thông báo thử',
      'Nếu bạn thấy, nghe hoặc cảm nhận được rung thì thông báo đã hoạt động.',
      _notificationDetails,
    );
  }

  /// Hẹn một thông báo thử sau [delay] bằng cùng cơ chế như nhắc hạn công việc.
  static Future<void> scheduleTest(Duration delay) async {
    await _plugin.zonedSchedule(
      _testScheduledNotificationId,
      'Thông báo hẹn giờ thử',
      'Nhắc hạn công việc sẽ hiển thị giống như thế này.',
      tz.TZDateTime.now(tz.local).add(delay),
      _notificationDetails,
      androidScheduleMode: await _scheduleMode(),
    );
  }

  static Future<bool?> hasPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return android.areNotificationsEnabled();
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final options = await ios?.checkPermissions();
    return options?.isEnabled;
  }

  static int _notificationId(String taskId, int offset) {
    return '$_userNamespace:$taskId'.hashCode.abs() % 1000000 * 10 + offset;
  }

  static void setUser(String? userId) {
    _userNamespace = userId ?? 'guest';
  }

  static Future<void> cancelAll() async {
    await _plugin.cancelAll();
    await AlarmService.cancelAll();
  }

  /// Đặt lại nhắc việc cho công việc. Lỗi của hệ thống thông báo chỉ được ghi
  /// log, không làm hỏng thao tác lưu công việc của người dùng.
  static Future<void> scheduleForTask(TaskModel task) async {
    try {
      await _scheduleForTask(task);
    } catch (error, stackTrace) {
      AppLog.error('NotificationService.scheduleForTask', error, stackTrace);
    }
  }

  static Future<void> _scheduleForTask(TaskModel task) async {
    await cancelForTask(task.id);
    if (!SettingsService.notificationsEnabled ||
        task.isCompleted ||
        task.dueDate == null) {
      return;
    }

    final dueDate = tz.TZDateTime.from(task.dueDate!, tz.local);
    final reminderDate = dueDate.subtract(
      Duration(minutes: SettingsService.reminderMinutes),
    );
    final now = tz.TZDateTime.now(tz.local);
    final scheduleMode = await _scheduleMode();

    if (reminderDate.isAfter(now)) {
      await _plugin.zonedSchedule(
        _notificationId(task.id, 1),
        'Sắp đến hạn công việc',
        task.title,
        reminderDate,
        _notificationDetails,
        androidScheduleMode: scheduleMode,
        payload: _payloadFor(task.id),
      );
    }

    final isAlarm = _isAlarmTask(task);
    if (dueDate.isAfter(now)) {
      if (isAlarm) {
        await AlarmService.schedule(
          id: _notificationId(task.id, 2),
          at: task.dueDate!,
          title: 'Đến hạn công việc',
          body: task.title,
          taskId: task.id,
          priority: priorityFor(task.priorityLevel),
        );
      } else {
        await _plugin.zonedSchedule(
          _notificationId(task.id, 2),
          'Đến hạn công việc',
          task.title,
          dueDate,
          _notificationDetails,
          androidScheduleMode: scheduleMode,
          payload: _payloadFor(task.id),
        );
      }
    }

    // Việc có báo thức đã đổ chuông đúng hạn, không cần thêm thông báo quá hạn.
    if (isAlarm) {
      return;
    }

    final overdueDate = dueDate.add(const Duration(minutes: 1));
    if (overdueDate.isAfter(now)) {
      await _plugin.zonedSchedule(
        _notificationId(task.id, 3),
        'Công việc đã quá hạn',
        task.title,
        overdueDate,
        _notificationDetails,
        androidScheduleMode: scheduleMode,
        payload: _payloadFor(task.id),
      );
    }
  }

  static Future<void> cancelForTask(String taskId) async {
    try {
      await _cancelForTask(taskId);
    } catch (error, stackTrace) {
      AppLog.error('NotificationService.cancelForTask', error, stackTrace);
    }
  }

  static Future<void> _cancelForTask(String taskId) async {
    await _plugin.cancel(_notificationId(taskId, 1));
    await _plugin.cancel(_notificationId(taskId, 2));
    await _plugin.cancel(_notificationId(taskId, 3));
    await AlarmService.cancel(_notificationId(taskId, 2));
  }

  /// Payload mang theo người dùng và việc, để isolate nền tính đúng mã thông báo.
  static String _payloadFor(String taskId) => '$_userNamespace|$taskId';

  static Future<File> _pendingFile() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}${Platform.pathSeparator}$_pendingFileName');
  }

  /// Ghi yêu cầu hoàn thành và hủy các thông báo còn lại của việc đó.
  static Future<void> recordCompletion(NotificationResponse response) async {
    if (response.actionId != completeTaskActionId) {
      return;
    }
    final payload = response.payload;
    final separator = payload?.indexOf('|') ?? -1;
    if (payload == null || separator <= 0) {
      return;
    }
    final namespace = payload.substring(0, separator);
    final taskId = payload.substring(separator + 1);
    final file = await _pendingFile();
    await file.writeAsString(
      '$namespace|$taskId\n',
      mode: FileMode.append,
      flush: true,
    );
    // Hủy các nhắc còn lại ngay, kể cả khi app chưa mở.
    final previous = _userNamespace;
    _userNamespace = namespace;
    try {
      await _plugin.cancel(_notificationId(taskId, 1));
      await _plugin.cancel(_notificationId(taskId, 2));
      await _plugin.cancel(_notificationId(taskId, 3));
    } catch (error, stackTrace) {
      AppLog.error('NotificationService.recordCompletion', error, stackTrace);
    } finally {
      _userNamespace = previous;
    }
  }

  /// Áp dụng các yêu cầu hoàn thành đã ghi. Yêu cầu của tài khoản khác được
  /// giữ lại cho lần đăng nhập sau.
  static Future<void> processPendingCompletions() async {
    final file = await _pendingFile();
    if (!await file.exists()) {
      return;
    }
    final lines = (await file.readAsLines()).where((l) => l.isNotEmpty);
    final remaining = <String>[];
    for (final line in lines) {
      final separator = line.indexOf('|');
      if (separator <= 0) {
        continue;
      }
      final namespace = line.substring(0, separator);
      final taskId = line.substring(separator + 1);
      if (namespace != _userNamespace) {
        remaining.add(line);
        continue;
      }
      final task = LocalDb.getTask(taskId);
      if (task != null && !task.isCompleted) {
        await LocalDb.toggleCompleted(taskId);
      }
    }
    await file.writeAsString(
      remaining.isEmpty ? '' : '${remaining.join('\n')}\n',
      flush: true,
    );
  }

  static Future<void> _onForegroundResponse(
    NotificationResponse response,
  ) async {
    try {
      await recordCompletion(response);
      await applyPendingCompletions();
    } catch (error, stackTrace) {
      AppLog.error(
        'NotificationService.onForegroundResponse',
        error,
        stackTrace,
      );
    }
  }

  /// Áp dụng yêu cầu hoàn thành đang chờ, lỗi chỉ được ghi log.
  static Future<void> applyPendingCompletions() async {
    try {
      await processPendingCompletions();
    } catch (error, stackTrace) {
      AppLog.error('NotificationService.applyPending', error, stackTrace);
    }
  }

  static Future<void> syncTasks(Iterable<TaskModel> tasks) async {
    for (final task in tasks) {
      await scheduleForTask(task);
    }
  }
}
