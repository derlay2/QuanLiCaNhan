import 'package:flutter/services.dart';

class GmailNotification {
  const GmailNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.receivedAt,
    required this.packageName,
  });

  final String id;
  final String title;
  final String body;
  final DateTime receivedAt;
  final String packageName;

  factory GmailNotification.fromMap(Map<dynamic, dynamic> map) {
    return GmailNotification(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['receivedAt'] as num?)?.toInt() ?? 0,
      ),
      packageName: map['packageName'] as String? ?? '',
    );
  }
}

/// Ứng dụng có thể được theo dõi thông báo. Chỉ các app được bật mới được lưu.
class NotificationSource {
  const NotificationSource(this.packageName, this.label);

  final String packageName;
  final String label;

  static const gmail = NotificationSource('com.google.android.gm', 'Gmail');

  static const all = [
    gmail,
    NotificationSource('com.zing.zalo', 'Zalo'),
    NotificationSource('com.google.android.apps.messaging', 'Tin nhắn'),
    NotificationSource('com.facebook.orca', 'Messenger'),
    NotificationSource('com.microsoft.office.outlook', 'Outlook'),
  ];

  static String labelFor(String packageName) {
    for (final source in all) {
      if (source.packageName == packageName) {
        return source.label;
      }
    }
    return packageName;
  }
}

class GmailNotificationService {
  GmailNotificationService._();

  /// False ở bản APK không có quyền đọc thông báo
  /// (build với `--dart-define=NOTIFICATION_ACCESS=false`).
  static const isSupported = bool.fromEnvironment(
    'NOTIFICATION_ACCESS',
    defaultValue: true,
  );

  static const _channel = MethodChannel('quan_ly_ca_nhan/gmail_notifications');

  static Future<bool> hasNotificationAccess() async {
    return await _channel.invokeMethod<bool>('hasNotificationAccess') ?? false;
  }

  static Future<void> openNotificationAccessSettings() async {
    await _channel.invokeMethod<void>('openNotificationAccessSettings');
  }

  /// Các app đang được phép lưu thông báo.
  static Future<Set<String>> getWatchedPackages() async {
    final result = await _channel.invokeListMethod<String>(
      'getWatchedPackages',
    );
    return {...?result};
  }

  /// Quét lại thông báo đang hiện trên thanh thông báo. Trả về số đã quét, `-1` nếu chưa kết nối.
  static Future<int> rescan() async {
    return await _channel.invokeMethod<int>('rescanNotifications') ?? -1;
  }

  /// Lấy mọi thông báo đang hiện từ mọi app. Trả về số đã lấy, `-1` nếu chưa kết nối.
  static Future<int> rescanAll() async {
    return await _channel.invokeMethod<int>('rescanAllNotifications') ?? -1;
  }

  static Future<void> setWatchedPackages(Set<String> packages) async {
    await _channel.invokeMethod<void>('setWatchedPackages', {
      'packages': packages.toList(),
    });
  }

  /// Thông báo đã lưu của các app đang được theo dõi. Thông báo cũ của app
  /// vừa bị tắt sẽ không hiện ra.
  static Future<List<GmailNotification>> getNotifications() async {
    final watched = await getWatchedPackages();
    final result = await _channel.invokeListMethod<dynamic>(
      'getGmailNotifications',
    );
    return (result ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(GmailNotification.fromMap)
        .where((notification) => watched.contains(notification.packageName))
        .toList();
  }

  static Future<void> clearNotifications() async {
    await _channel.invokeMethod<void>('clearGmailNotifications');
  }
}
