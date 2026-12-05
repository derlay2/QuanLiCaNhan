import '../services/gmail_notification_service.dart';

/// Chuẩn bị nội dung thông báo Gmail để tóm tắt. Chỉ dùng tiêu đề và 2 câu đầu
/// của phần xem trước có sẵn trên máy. Không đọc toàn bộ email.
class EmailSummarizer {
  static const maxItems = 5;
  static const _maxSentences = 2;
  static const _maxLineLength = 240;

  /// Lấy [maxItems] thông báo mới nhất, mới nhất đứng trước.
  static List<GmailNotification> latest(List<GmailNotification> items) {
    final sorted = [...items]
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return sorted.take(maxItems).toList();
  }

  /// Prompt gửi cho model trên máy, mỗi thông báo một dòng.
  static String promptFor(List<GmailNotification> items) {
    final lines = [for (final item in latest(items)) '- ${_line(item)}'];
    return 'Các thông báo Gmail gần đây:\n${lines.join('\n')}\n'
        'Hãy tóm tắt ngắn gọn các thông báo này và nêu việc cần làm nếu có.';
  }

  /// Bản tóm tắt không cần model, dùng khi model không chạy được.
  static String plainSummary(List<GmailNotification> items) {
    if (items.isEmpty) {
      return 'Không có thông báo Gmail nào.';
    }
    final shown = latest(items);
    final lines = [for (final item in shown) '- ${_line(item)}'];
    final more = items.length - shown.length;
    final tail = more > 0 ? '\n... và $more thông báo khác.' : '';
    return 'Có ${items.length} thông báo Gmail, 5 thông báo mới nhất:\n'
        '${lines.join('\n')}$tail';
  }

  /// Tiêu đề, kèm tối đa 2 câu đầu của nội dung. Giữ nguyên văn, không diễn giải.
  static String _line(GmailNotification item) {
    final title = item.title.trim();
    final lead = _leadSentences(item.body);
    if (lead.isEmpty) {
      return title;
    }
    return '$title: $lead';
  }

  /// Lấy tối đa [_maxSentences] câu đầu. Câu kết thúc bằng `.`, `!` hoặc `?`
  /// và theo sau là khoảng trắng hoặc xuống dòng. Số như `10.000` không bị tách.
  static String _leadSentences(String body) {
    final flat = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) {
      return '';
    }
    final sentences = flat.split(RegExp(r'(?<=[.!?])\s+'));
    var lead = sentences.take(_maxSentences).join(' ');
    if (lead.length > _maxLineLength) {
      lead = '${lead.substring(0, _maxLineLength).trimRight()}...';
    }
    return lead;
  }
}
