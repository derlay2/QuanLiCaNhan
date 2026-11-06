import '../services/gmail_notification_service.dart';

class GmailNotificationDigest {
  const GmailNotificationDigest({
    required this.notifications,
    required this.from,
    required this.to,
  });

  final List<GmailNotification> notifications;
  final DateTime from;
  final DateTime to;

  int get count => notifications.length;

  List<GmailNotification> get highlights => notifications.take(5).toList();

  static GmailNotificationDigest create(
    Iterable<GmailNotification> source, {
    DateTime? now,
  }) {
    final end = now ?? DateTime.now();
    final start = end.subtract(const Duration(days: 7));
    final unique = <String, GmailNotification>{};
    for (final notification in source) {
      if (notification.packageName != 'com.google.android.gm' ||
          notification.receivedAt.isBefore(start) ||
          notification.receivedAt.isAfter(end)) {
        continue;
      }
      // Cùng một email có thể được đăng lại với nội dung dài hơn hoặc key khác,
      // nên so sánh người gửi và phần đầu nội dung thay vì toàn bộ.
      final opening = notification.body.length > 80
          ? notification.body.substring(0, 80)
          : notification.body;
      unique['${notification.title}|$opening'] = notification;
    }
    final recent = unique.values.toList()
      ..sort((first, second) => second.receivedAt.compareTo(first.receivedAt));
    return GmailNotificationDigest(
      notifications: List.unmodifiable(recent),
      from: start,
      to: end,
    );
  }
}
