import '../services/gmail_notification_service.dart';

/// Chuẩn bị nội dung thông báo Gmail để tóm tắt. Chỉ dùng title và đoạn xem trước
/// có sẵn trên máy, không đọc toàn bộ email.
class EmailSummarizer {
  static const _maxItems = 8;
  static const _maxBodyLength = 160;

  /// Prompt gửi cho model trên máy, mỗi thông báo một dòng.
  static String promptFor(List<GmailNotification> items) {
    final lines = [
      for (final item in items.take(_maxItems)) '- ${_line(item)}',
    ];
    return 'Các thông báo Gmail gần đây:\n${lines.join('\n')}\n'
        'Hãy tóm tắt ngắn gọn các thông báo này và nêu việc cần làm nếu có.';
  }

  /// Bản tóm tắt không cần model, dùng khi model không chạy được.
  static String plainSummary(List<GmailNotification> items) {
    if (items.isEmpty) {
      return 'Không có thông báo Gmail nào.';
    }
    final shown = items.take(_maxItems);
    final lines = [for (final item in shown) '- ${_line(item)}'];
    final more = items.length - shown.length;
    final tail = more > 0 ? '\n... và $more thông báo khác.' : '';
    return 'Có ${items.length} thông báo Gmail:\n${lines.join('\n')}$tail';
  }

  static String _line(GmailNotification item) {
    final title = item.title.trim();
    final body = item.body.trim();
    final shortBody = body.length > _maxBodyLength
        ? '${body.substring(0, _maxBodyLength)}...'
        : body;
    if (shortBody.isEmpty) {
      return title;
    }
    return '$title: $shortBody';
  }
}
