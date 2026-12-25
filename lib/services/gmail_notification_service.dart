import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/app_log.dart';

class GmailNotification {
  const GmailNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.receivedAt,
    required this.packageName,
    this.appName = '',
  });

  final String id;
  final String title;
  final String body;
  final DateTime receivedAt;
  final String packageName;

  /// Tên ứng dụng do Android cung cấp, rỗng nếu không biết.
  final String appName;

  factory GmailNotification.fromMap(Map<dynamic, dynamic> map) {
    return GmailNotification(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['receivedAt'] as num?)?.toInt() ?? 0,
      ),
      packageName: map['packageName'] as String? ?? '',
      appName: map['appName'] as String? ?? '',
    );
  }
}

/// Ứng dụng đã gửi thông báo, dùng để lọc danh sách đang xem.
class NotificationSource {
  const NotificationSource(this.packageName, this.label);

  final String packageName;
  final String label;

  static const _knownLabels = {
    'com.google.android.gm': 'Gmail',
    'com.zing.zalo': 'Zalo',
    'com.google.android.apps.messaging': 'Tin nhắn',
    'com.facebook.orca': 'Messenger',
    'com.microsoft.office.outlook': 'Outlook',
  };

  static String labelOf(GmailNotification item) =>
      _knownLabels[item.packageName] ??
      (item.appName.isEmpty ? item.packageName : item.appName);

  /// Các ứng dụng có mặt trong [items], theo thứ tự xuất hiện.
  static List<NotificationSource> of(Iterable<GmailNotification> items) {
    final labels = <String, String>{};
    for (final item in items) {
      labels.putIfAbsent(item.packageName, () => labelOf(item));
    }
    return [
      for (final MapEntry(:key, :value) in labels.entries)
        NotificationSource(key, value),
    ];
  }
}

/// Kết quả một lần quét thanh thông báo.
class NotificationScan {
  const NotificationScan({
    required this.saved,
    required this.apps,
    required this.skippedOtp,
  });

  final int saved;
  final int apps;

  /// Số thông báo bị bỏ qua vì trông giống mã OTP.
  final int skippedOtp;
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

  /// Lấy mọi thông báo đang hiện trên thanh thông báo, của tất cả ứng dụng. Đây là
  /// lúc duy nhất app đọc thông báo. Trả về `null` nếu Android chưa kết nối.
  static Future<NotificationScan?> scan() async {
    final result = await _channel.invokeMapMethod<String, int>(
      'scanNotifications',
    );
    if (result == null) {
      return null;
    }
    return NotificationScan(
      saved: result['saved'] ?? 0,
      apps: result['apps'] ?? 0,
      skippedOtp: result['skippedOtp'] ?? 0,
    );
  }

  /// Thông báo đã lưu từ các lần quét trước.
  static Future<List<GmailNotification>> getNotifications() async {
    final result = await _channel.invokeListMethod<dynamic>(
      'getGmailNotifications',
    );
    return (result ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(GmailNotification.fromMap)
        .toList();
  }

  /// Đăng xuất: xóa thông báo đã lưu để người dùng sau trên máy không đọc được.
  static Future<void> clearOnSignOut() async {
    if (!isSupported || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await clearNotifications();
    } catch (error, stackTrace) {
      AppLog.error('GmailNotificationService.clear', error, stackTrace);
    }
  }

  static Future<void> clearNotifications() async {
    await _channel.invokeMethod<void>('clearGmailNotifications');
  }
}
