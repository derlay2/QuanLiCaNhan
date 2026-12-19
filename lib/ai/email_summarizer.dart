import '../services/gmail_notification_service.dart';

/// Chuẩn bị nội dung thông báo Gmail để tóm tắt. Chỉ dùng tiêu đề và 2 câu đầu
/// của phần xem trước có sẵn trên máy. Không đọc toàn bộ email.
class EmailSummarizer {
  static const maxItems = 5;
  static const maxBatchedItems = 40;
  static const batchChars = 1200;
  static const _maxSentences = 2;
  static const _maxLineLength = 240;
  static const _maxTitleLength = 160;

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

  /// Chia toàn bộ thông báo (mới nhất trước) thành nhiều prompt, mỗi prompt không
  /// vượt quá [batchChars] ký tự nội dung. Giới hạn số thông báo để thời gian
  /// chạy model trên máy vẫn chấp nhận được.
  static List<String> batchPrompts(List<GmailNotification> items) {
    final sorted = [...items]
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    final lines = [
      for (final item in sorted.take(maxBatchedItems)) '- ${_line(item)}',
    ];
    final prompts = <String>[];
    var current = <String>[];
    var size = 0;
    for (final line in lines) {
      if (current.isNotEmpty && size + line.length > batchChars) {
        prompts.add(_wrap(current));
        current = <String>[];
        size = 0;
      }
      current.add(line);
      size += line.length + 1;
    }
    if (current.isNotEmpty) {
      prompts.add(_wrap(current));
    }
    return prompts;
  }

  static String _wrap(List<String> lines) {
    return 'Các thông báo Gmail gần đây:\n${lines.join('\n')}\n'
        'Hãy tóm tắt ngắn gọn các thông báo này và nêu việc cần làm nếu có.';
  }

  /// Số thông báo mới nhất được model tóm tắt, mỗi thông báo một lần gọi riêng.
  static const maxSummarized = 10;

  /// Các thông báo sẽ được model tóm tắt, mới nhất đứng trước.
  static List<GmailNotification> summarizeTargets(
    List<GmailNotification> items,
  ) {
    final sorted = [...items]
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return sorted.take(maxSummarized).toList();
  }

  /// Nội dung một thông báo đã rút gọn: đây là văn bản đưa cho model và cũng là
  /// nguồn để kiểm tra ngày giờ, số tiền trong câu trả lời.
  static String lineFor(GmailNotification item) => _line(item);

  /// Prompt cho đúng một thông báo, để model không phải gom nhiều thông báo cùng lúc.
  static String promptForOne(GmailNotification item) =>
      'Thông báo:\n${_line(item)}\nHãy viết đúng một câu tóm tắt cho thông báo này.';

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
    var title = item.title.trim();
    if (title.length > _maxTitleLength) {
      title = '${title.substring(0, _maxTitleLength).trimRight()}...';
    }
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
