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
      _collect(
        input.split(_lineBreak).map((line) => _Entry(text: line)),
        now ?? DateTime.now(),
      );

  /// Mỗi dòng bảng (ví dụ từ file Excel) là một đơn vị; các ô không rỗng được
  /// nối lại bằng khoảng trắng để tìm ngày giờ. Tên công việc lấy từ ô chữ đầu
  /// tiên của dòng, nên các cột như ghi chú hay số thứ tự không bị gộp vào tên.
  static List<DetectedDeadline> extractFromRows(
    List<List<String>> rows, {
    DateTime? now,
  }) {
    final entries = [
      for (final row in rows)
        if (row.any((cell) => cell.trim().isNotEmpty))
          _Entry(
            text: row
                .where((cell) => cell.trim().isNotEmpty)
                .map((cell) => cell.trim())
                .join(' '),
            titleCell: row
                .map((cell) => cell.trim())
                .firstWhere(_hasLetters, orElse: () => ''),
          ),
    ];
    return _collect(entries, now ?? DateTime.now());
  }

  static final _letter = RegExp(r'[a-zA-ZÀ-ỹĐđ]');

  static bool _hasLetters(String cell) => _letter.hasMatch(cell);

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

  /// Ngày sang năm mới xa hơn mức này thì coi là tin nhắn cũ.
  static const _newYearWindow = Duration(days: 90);

  /// Cuối tháng 12, "ngày 5/1" không ghi năm là ngày sắp tới của năm sau, còn
  /// "ngày 20/11" là hạn đã qua. Chỉ nhận khi cùng ngày tháng đó ở năm sau và
  /// còn gần; "ngày 25" không ghi tháng thì giữ nguyên.
  static DateTime? _acrossNewYear(String source, DateTime? due, DateTime now) {
    if (due == null || !due.isBefore(now)) {
      return due;
    }
    final next = VoiceTaskParser.parse(source, now: now).dueDate;
    final sameDayNextYear =
        next != null &&
        next.year == due.year + 1 &&
        next.month == due.month &&
        next.day == due.day;
    return sameDayNextYear && next.difference(now) <= _newYearWindow
        ? next
        : due;
  }

  static List<DetectedDeadline> _collect(
    Iterable<_Entry> entries,
    DateTime currentTime,
  ) {
    final results = <DetectedDeadline>[];
    final seen = <String>{};

    for (final entry in entries) {
      final cleaned = entry.text.replaceFirst(_bullet, '').trim();
      if (cleaned.isEmpty) {
        continue;
      }
      final segments = cleaned.split(_sentenceBreak);
      for (final segment in segments) {
        final source = segment.trim();
        if (source.length < 3) {
          continue;
        }
        final parsed = VoiceTaskParser.parse(
          source,
          now: currentTime,
          rollPastDateToNextYear: false,
        );
        final dueDate = _acrossNewYear(source, parsed.dueDate, currentTime);
        // Dòng bảng chỉ có một câu: lấy tên từ ô tiêu đề, không lấy cả dòng.
        final hint = entry.titleCell;
        final title = (segments.length == 1 && hint.isNotEmpty)
            ? _titleOf(hint, currentTime, fallback: parsed.title)
            : parsed.title.trim();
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

/// Một đơn vị đầu vào: một dòng văn bản, hoặc một dòng bảng Excel. Với dòng
/// bảng, [titleCell] là ô chữ dùng làm tên công việc.
class _Entry {
  const _Entry({required this.text, this.titleCell = ''});

  final String text;
  final String titleCell;
}

/// Tên công việc lấy từ một ô; phần ngày giờ trong ô bị bỏ đi bởi parser.
String _titleOf(String cell, DateTime now, {required String fallback}) {
  final title = VoiceTaskParser.parse(cell, now: now).title.trim();
  return title.isEmpty ? fallback.trim() : title;
}
