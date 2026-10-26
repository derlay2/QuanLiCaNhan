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

class GmailNotificationService {
  GmailNotificationService._();

  static const _channel = MethodChannel('quan_ly_ca_nhan/gmail_notifications');

  static Future<bool> hasNotificationAccess() async {
    return await _channel.invokeMethod<bool>('hasNotificationAccess') ?? false;
  }

  static Future<void> openNotificationAccessSettings() async {
    await _channel.invokeMethod<void>('openNotificationAccessSettings');
  }

  static Future<List<GmailNotification>> getNotifications() async {
    final result = await _channel.invokeListMethod<dynamic>(
      'getGmailNotifications',
    );
    return (result ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(GmailNotification.fromMap)
        .where(
          (notification) => notification.packageName == 'com.google.android.gm',
        )
        .toList();
  }

  static Future<void> clearNotifications() async {
    await _channel.invokeMethod<void>('clearGmailNotifications');
  }
}
