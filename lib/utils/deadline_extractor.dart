import '../models/task_model.dart';
import 'voice_task_parser.dart';

/// Một công việc có hạn chót được nhận diện từ văn bản dán vào.
class DetectedDeadline {
  const DetectedDeadline({
    required this.source,
    required this.title,
    required this.dueDate,
  });

  /// Câu gốc trong văn bản, để người dùng đối chiếu.
  final String source;
  final String title;
  final DateTime dueDate;
}

/// Quét văn bản nhiều dòng (tin nhắn, email, danh sách việc) và tìm các câu
/// có ngày giờ. Mỗi câu được phân tích bằng [VoiceTaskParser].
///
/// Ví dụ: "- Nộp báo cáo trước 17h ngày 10/12." -> công việc "Nộp báo cáo"
/// với hạn chót 10/12 lúc 17:00.
class DeadlineExtractor {
  DeadlineExtractor._();

  static const maxResults = 30;

  static final _bullet = RegExp(r'^\s*(?:[-*•·]+|\d{1,2}[.)])\s+');
  static final _lineBreak = RegExp(r'[\r\n]+');
  static final _sentenceBreak = RegExp(r'(?<=[.;!?])\s+');

  static List<DetectedDeadline> extract(String input, {DateTime? now}) =>
      _collect(input.split(_lineBreak), now ?? DateTime.now());

  /// Mỗi dòng bảng (ví dụ từ file Excel) là một đơn vị; các ô không rỗng được
  /// nối lại bằng khoảng trắng.
  static List<DetectedDeadline> extractFromRows(
    List<List<String>> rows, {
    DateTime? now,
  }) {
    final lines = [
      for (final row in rows)
        row.where((cell) => cell.trim().isNotEmpty).join(' '),
    ];
    return _collect(lines, now ?? DateTime.now());
  }

  /// Bỏ các công việc đã có cùng tên và cùng hạn chót, để nhập lại cùng một
  /// nguồn không tạo bản trùng.
  static List<DetectedDeadline> withoutExisting(
    List<DetectedDeadline> found,
    Iterable<TaskModel> existing,
  ) {
    final keys = {
      for (final task in existing)
        if (task.dueDate != null) _key(task.title.trim(), task.dueDate!),
    };
    return [
      for (final item in found)
        if (!keys.contains(_key(item.title, item.dueDate))) item,
    ];
  }

  static String _key(String title, DateTime dueDate) =>
      '${title.trim().toLowerCase()}|${dueDate.toIso8601String()}';

  static List<DetectedDeadline> _collect(
    Iterable<String> lines,
    DateTime currentTime,
  ) {
    final results = <DetectedDeadline>[];
    final seen = <String>{};

    for (final line in lines) {
      final cleaned = line.replaceFirst(_bullet, '').trim();
      if (cleaned.isEmpty) {
        continue;
      }
      for (final segment in cleaned.split(_sentenceBreak)) {
        final source = segment.trim();
        if (source.length < 3) {
          continue;
        }
        final parsed = VoiceTaskParser.parse(source, now: currentTime);
        final dueDate = parsed.dueDate;
        final title = parsed.title.trim();
        // Bỏ câu không có ngày giờ, không có tên việc, hoặc đã trôi qua
        // (thường là tin nhắn cũ được dán lại).
        if (dueDate == null || title.isEmpty || dueDate.isBefore(currentTime)) {
          continue;
        }
        if (!seen.add(_key(title, dueDate))) {
          continue;
        }
        results.add(
          DetectedDeadline(source: source, title: title, dueDate: dueDate),
        );
        if (results.length >= maxResults) {
          return results;
        }
      }
    }
    return results;
  }
}
