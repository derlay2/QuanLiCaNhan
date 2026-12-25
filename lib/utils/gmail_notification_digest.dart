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

  /// Chỉ lấy thông báo từ các app trong [packages]; để trống là lấy mọi app.
  static GmailNotificationDigest create(
    Iterable<GmailNotification> source, {
    DateTime? now,
    Set<String> packages = const {},
  }) {
    final end = now ?? DateTime.now();
    final start = end.subtract(const Duration(days: 7));
    // Mỗi thông báo được nhận diện theo hai khóa: key hệ thống (id) và nội dung
    // (người gửi + phần đầu nội dung). Hai thông báo trùng ở bất kỳ khóa nào
    // đều được coi là một; bản đến sau sẽ thay thế bản đến trước.
    final slots = <GmailNotification>[];
    final slotByKey = <String, int>{};
    for (final notification in source) {
      if ((packages.isNotEmpty &&
              !packages.contains(notification.packageName)) ||
          notification.receivedAt.isBefore(start) ||
          notification.receivedAt.isAfter(end)) {
        continue;
      }
      final keys = _dedupeKeys(notification);
      final existing = keys
          .map((key) => slotByKey[key])
          .whereType<int>()
          .toSet();
      final index = existing.isEmpty ? slots.length : existing.first;
      if (existing.isEmpty) {
        slots.add(notification);
      } else {
        slots[index] = notification;
      }
      for (final key in keys) {
        slotByKey[key] = index;
      }
    }
    final recent = slots.toList()
      ..sort((first, second) => second.receivedAt.compareTo(first.receivedAt));
    return GmailNotificationDigest(
      notifications: List.unmodifiable(recent),
      from: start,
      to: end,
    );
  }
}

List<String> _dedupeKeys(GmailNotification notification) {
  final opening = notification.body.length > 80
      ? notification.body.substring(0, 80)
      : notification.body;
  return [
    if (notification.id.isNotEmpty) 'id:${notification.id}',
    'content:${notification.title}|$opening',
  ];
}
