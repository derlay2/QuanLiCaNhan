import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/alarm_service.dart';
import 'package:quan_ly_ca_nhan/services/notification_service.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
// ignore: depend_on_referenced_packages, gói alarm dùng nó để lưu báo thức
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:io';

import 'test_helpers.dart';

/// Thay phần Android của gói thông báo và báo thức, để biết app đã hẹn những gì.
class _FakeAndroid {
  _FakeAndroid() {
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      _onNotificationCall,
    );
    for (final method in ['setAlarm', 'stopAlarm', 'stopAll']) {
      _mockAlarm(method, (arguments) {
        if (method == 'setAlarm') {
          alarms++;
        }
        return [null];
      });
    }
    _mockAlarm('isRinging', (_) => [false]);
  }

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Thông báo đang chờ: mã -> giờ hẹn dạng "2026-12-25T09:00:00".
  final Map<int, String> pending = {};
  final Map<int, String> titles = {};
  final List<int> shown = [];
  final List<Map<Object?, Object?>> details = [];
  int alarms = 0;
  bool canExact = true;

  void _mockAlarm(String method, List<Object?> Function(Object?) reply) {
    const codec = StandardMessageCodec();
    messenger.setMockMessageHandler(
      'dev.flutter.pigeon.alarm.AlarmApi.$method',
      (message) async => codec.encodeMessage(reply(null)),
    );
  }

  Future<Object?> _onNotificationCall(MethodCall call) async {
    final arguments = call.arguments;
    switch (call.method) {
      case 'zonedSchedule':
        final map = arguments as Map<Object?, Object?>;
        final id = map['id']! as int;
        pending[id] = map['scheduledDateTime']! as String;
        titles[id] = map['title']! as String;
        details.add(map['platformSpecifics']! as Map<Object?, Object?>);
      case 'show':
        shown.add((arguments as Map<Object?, Object?>)['id']! as int);
      case 'cancel':
        pending.remove((arguments as Map<Object?, Object?>)['id']);
      case 'cancelAll':
        pending.clear();
      case 'pendingNotificationRequests':
        return [
          for (final id in pending.keys)
            {'id': id, 'title': '', 'body': '', 'payload': ''},
        ];
      case 'canScheduleExactNotifications':
        return canExact;
      case 'initialize':
      case 'requestNotificationsPermission':
        return true;
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late _FakeAndroid android;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('notification_test');
    Hive.init(directory.path);
    useMemoryKeyStore();
    await SettingsService.init();
    android = _FakeAndroid();
    await AlarmService.init();
    await NotificationService.init();
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await Hive.close();
    await directory.delete(recursive: true);
  });

  TaskModel task({
    TaskPriority priority = TaskPriority.medium,
    Duration? due,
  }) => TaskModel(
    id: 'a',
    title: 'Nộp báo cáo',
    createdAt: DateTime.now(),
    dueDate: DateTime.now().add(due ?? const Duration(days: 3)),
    priorityLevel: priority.index,
  );

  test(
    'viec thuong: nhac truoc, dung han va qua han, khong do chuong',
    () async {
      await NotificationService.scheduleForTask(task());
      expect(android.titles.values, [
        'Sắp đến hạn công việc',
        'Đến hạn công việc',
        'Công việc đã quá hạn',
      ]);
      expect(android.pending, hasLength(3));
      expect(android.alarms, 0);
    },
  );

  test('viec quan trong do chuong thay cho thong bao dung han', () async {
    await NotificationService.scheduleForTask(
      task(priority: TaskPriority.high),
    );
    expect(android.alarms, 1);
    expect(android.titles.values, ['Sắp đến hạn công việc']);
  });

  test(
    'sua viec thi thay lich cu, xong hoac tat thong bao thi huy het',
    () async {
      final item = task();
      await NotificationService.scheduleForTask(item);
      await NotificationService.scheduleForTask(item);
      expect(android.pending, hasLength(3));

      item.isCompleted = true;
      await NotificationService.scheduleForTask(item);
      expect(android.pending, isEmpty);

      item.isCompleted = false;
      await SettingsService.setNotificationsEnabled(false);
      await NotificationService.scheduleForTask(item);
      expect(android.pending, isEmpty);
    },
  );

  test('han qua gan thi bo nhac truoc, han da qua thi khong hen gi', () async {
    await NotificationService.scheduleForTask(
      task(due: const Duration(hours: 1)),
    );
    expect(android.titles.values, [
      'Đến hạn công việc',
      'Công việc đã quá hạn',
    ]);

    android.pending.clear();
    await NotificationService.scheduleForTask(
      task(due: const Duration(hours: -1)),
    );
    expect(android.pending, isEmpty);
  });

  test('bat khoa ung dung thi an noi dung tren man hinh khoa', () async {
    await NotificationService.scheduleForTask(task());
    final open = android.details.last['visibility'];
    await SettingsService.setAppLockEnabled(true);
    await NotificationService.scheduleForTask(task());
    expect(open, NotificationVisibility.public.index);
    expect(
      android.details.last['visibility'],
      NotificationVisibility.private.index,
    );
  });

  test('het gio tap trung duoc hen truoc, tam dung thi huy', () async {
    final end = DateTime.now().add(const Duration(minutes: 25));
    final ends = [
      (workEnded: true, at: end),
      (workEnded: false, at: end.add(const Duration(minutes: 5))),
    ];
    await NotificationService.scheduleFocusEnds(ends, restMinutes: 5);
    expect(android.titles.values, ['Hết giờ làm việc', 'Hết giờ nghỉ']);
    expect(android.pending, hasLength(2));

    // Hệ thống sẽ báo đúng giờ: app không báo thêm lần nữa.
    await NotificationService.showFocusPhaseEnded(
      workEnded: true,
      restMinutes: 5,
    );
    expect(android.shown, isEmpty);

    await NotificationService.scheduleFocusEnds(const [], restMinutes: 5);
    expect(android.pending, isEmpty);
  });

  test('khong co quyen bao thuc chinh xac thi app tu bao', () async {
    android.canExact = false;
    await NotificationService.scheduleFocusEnds([
      (workEnded: true, at: DateTime.now().add(const Duration(minutes: 25))),
    ], restMinutes: 5);
    await NotificationService.showFocusPhaseEnded(
      workEnded: true,
      restMinutes: 5,
    );
    expect(android.shown, hasLength(1));
  });

  test('du lieu di kem bao thuc: khu hoi, ban cu va bao lai', () {
    const payload = AlarmPayload(taskId: 'a', priority: TaskPriority.medium);
    final decoded = AlarmPayload.decode(payload.asSnoozed().encode());
    expect(decoded.taskId, 'a');
    expect(decoded.priority, TaskPriority.medium);
    expect(decoded.snoozed, isTrue);
    expect(AlarmPayload.decode('ma-viec-cu').taskId, 'ma-viec-cu');
    expect(AlarmPayload.decode(null).taskId, isNull);
  });
}
