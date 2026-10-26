import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/services/gmail_notification_service.dart';
import 'package:quan_ly_ca_nhan/utils/gmail_notification_digest.dart';

void main() {
  final now = DateTime(2026, 10, 25, 12);

  GmailNotification notification(String id, int daysAgo, String title) {
    return GmailNotification(
      id: id,
      title: title,
      body: 'Nội dung xem trước $title',
      receivedAt: now.subtract(Duration(days: daysAgo)),
      packageName: 'com.google.android.gm',
    );
  }

  test('chi lay thong bao Gmail trong 7 ngay va sap xep moi truoc', () {
    final digest = GmailNotificationDigest.create([
      notification('old', 8, 'Cũ'),
      notification('yesterday', 1, 'Hôm qua'),
      notification('today', 0, 'Hôm nay'),
    ], now: now);

    expect(digest.count, 2);
    expect(digest.highlights.map((item) => item.id), ['today', 'yesterday']);
  });

  test('loai notification khong phai Gmail va dedupe theo key', () {
    final gmail = notification('same-key', 1, 'Thư mới');
    final duplicate = notification('same-key', 0, 'Thư mới cập nhật');
    final otherApp = GmailNotification(
      id: 'other',
      title: 'Tin nhắn',
      body: 'Không lấy',
      receivedAt: now,
      packageName: 'com.example.chat',
    );

    final digest = GmailNotificationDigest.create([
      gmail,
      duplicate,
      otherApp,
    ], now: now);

    expect(digest.count, 1);
    expect(digest.highlights.single.title, 'Thư mới cập nhật');
  });
}
