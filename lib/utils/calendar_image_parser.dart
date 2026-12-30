import 'deadline_extractor.dart';
import 'vietnamese_text.dart';

/// Một dòng chữ nhận diện được trên ảnh, kèm vị trí (toạ độ pixel của ảnh).
class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

/// Đọc lưới lịch tháng/tuần trên ảnh (kiểu Google Calendar, Outlook...).
///
/// Cách làm: tiêu đề cột "T2 28/3" cho biết ngày của từng cột, các số ngày
/// đứng đầu mỗi ô cho biết từng hàng. Mỗi dòng chữ được gán vào một ô (cột
/// gần nhất, hàng ngay phía trên), rồi lọc theo tên hoặc biệt danh người dùng nhập.
class CalendarImageParser {
  CalendarImageParser._();

  /// Giờ mặc định khi sự kiện không ghi giờ.
  static const defaultHour = 9;

  static final _header = RegExp(
    r'^\s*(t[2-7]|cn|chu nhat)\s*(\d{1,2})\s*[/.-]\s*(\d{1,2})\s*$',
    caseSensitive: false,
  );
  static final _dayNumber = RegExp(r'^\s*\d{1,2}\s*$');
  static final _timeAmPm = RegExp(
    r'^\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)\s*',
    caseSensitive: false,
  );
  static final _fullDate = RegExp(r'(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})');

  static const _weekdayIndex = {
    't2': 0,
    't3': 1,
    't4': 2,
    't5': 3,
    't6': 4,
    't7': 5,
    'cn': 6,
    'chu nhat': 6,
  };

  /// Các sự kiện trên ảnh có tên (hoặc biệt danh) khớp với [query].
  static List<DetectedDeadline> forPerson(
    List<OcrLine> lines,
    String query, {
    required DateTime now,
  }) {
    final needle = foldVietnamese(query).trim();
    if (needle.isEmpty) {
      return const [];
    }
    return [
      for (final event in events(lines, now: now))
        if (foldVietnamese(event.source).contains(needle))
          event.title.isEmpty
              ? DetectedDeadline(
                  source: event.source,
                  title: query.trim(),
                  dueDate: event.dueDate,
                )
              : event,
    ];
  }

  /// Mọi sự kiện trong các ô lịch, theo ngày. Rỗng khi ảnh không phải lịch dạng
  /// ô. Tên có thể rỗng khi ô chỉ ghi giờ.
  static List<DetectedDeadline> events(
    List<OcrLine> lines, {
    required DateTime now,
  }) {
    if (lines.isEmpty) {
      return const [];
    }

    final headers = <_Column>[];
    for (final line in lines) {
      final match = _header.firstMatch(foldVietnamese(line.text));
      if (match == null) {
        continue;
      }
      final index = _weekdayIndex[match.group(1)!.toLowerCase()];
      final day = int.parse(match.group(2)!);
      final month = int.parse(match.group(3)!);
      if (index == null) {
        continue;
      }
      headers.add(
        _Column(
          index: index,
          centerX: line.centerX,
          centerY: line.centerY,
          day: day,
          month: month,
        ),
      );
    }
    if (headers.isEmpty) {
      return const [];
    }

    final headerY =
        headers.map((h) => h.centerY).reduce((a, b) => a + b) / headers.length;
    final firstHeader = headers.first;
    // Ưu tiên năm ghi rõ trên ảnh (ví dụ 28-03-2022); không có thì lấy năm gần hôm nay.
    final reference = _yearFromImage(lines) ?? now;
    final headerDate = _nearestYear(
      firstHeader.day,
      firstHeader.month,
      reference,
    );
    // Ngày thứ Hai của tuần đầu tiên trong lưới.
    final weekStart = headerDate.subtract(Duration(days: firstHeader.index));

    final maxY = lines.map((l) => l.bottom).reduce((a, b) => a > b ? a : b);
    final rows = _rowTops(lines, headerY, maxY);
    if (rows.isEmpty) {
      return const [];
    }

    final result = <DetectedDeadline>[];
    for (final line in lines) {
      if (_header.hasMatch(foldVietnamese(line.text)) ||
          _dayNumber.hasMatch(line.text)) {
        continue;
      }
      if (line.centerY <= headerY) {
        continue;
      }
      final column = _nearestColumn(headers, line.centerX);
      final row = _rowOf(rows, line.centerY);
      if (column == null || row == null) {
        continue;
      }

      final base = weekStart.add(Duration(days: 7 * row + column));
      final parsed = _parseEvent(line.text, base);
      result.add(
        DetectedDeadline(
          source: line.text.trim(),
          title: parsed.title,
          dueDate: parsed.dueDate,
        ),
      );
    }

    result.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return result;
  }

  /// Tách giờ và ngày ghi rõ (nếu có) khỏi tên sự kiện.
  static ({String title, DateTime dueDate}) _parseEvent(
    String text,
    DateTime base,
  ) {
    var day = base;
    var title = text.trim();

    final full = _fullDate.firstMatch(text);
    if (full != null) {
      day = DateTime(
        int.parse(full.group(3)!),
        int.parse(full.group(2)!),
        int.parse(full.group(1)!),
      );
      title = title.replaceFirst(full.group(0)!, '').trim();
    }

    var hour = defaultHour;
    var minute = 0;
    final amPm = _timeAmPm.firstMatch(title);
    if (amPm != null) {
      hour = _to24(int.parse(amPm.group(1)!), amPm.group(3)!);
      minute = int.parse(amPm.group(2) ?? '0');
      title = title.substring(amPm.end).trim();
    }
    title = title.replaceAll(RegExp(r'\s+'), ' ').trim();

    return (
      title: title,
      dueDate: DateTime(day.year, day.month, day.day, hour, minute),
    );
  }

  static int _to24(int hour, String suffix) {
    final pm = suffix.toLowerCase() == 'pm';
    if (pm && hour < 12) {
      return hour + 12;
    }
    if (!pm && hour == 12) {
      return 0;
    }
    return hour;
  }

  /// Ngày có đủ năm đầu tiên trên ảnh, làm mốc để suy ra năm cho tiêu đề cột.
  static DateTime? _yearFromImage(List<OcrLine> lines) {
    for (final line in lines) {
      final match = _fullDate.firstMatch(line.text);
      if (match != null) {
        return DateTime(
          int.parse(match.group(3)!),
          int.parse(match.group(2)!),
          int.parse(match.group(1)!),
        );
      }
    }
    return null;
  }

  /// Năm gần [reference] nhất cho ngày/tháng trong tiêu đề, vì tiêu đề không ghi năm.
  static DateTime _nearestYear(int day, int month, DateTime now) {
    DateTime? best;
    for (final year in [now.year - 1, now.year, now.year + 1]) {
      final candidate = DateTime(year, month, day);
      if (best == null ||
          candidate.difference(now).abs() < best.difference(now).abs()) {
        best = candidate;
      }
    }
    return best!;
  }

  /// Vị trí đỉnh của từng hàng, lấy từ các số ngày nằm dưới tiêu đề.
  static List<double> _rowTops(
    List<OcrLine> lines,
    double headerY,
    double maxY,
  ) {
    final ys = <double>[
      for (final line in lines)
        if (line.centerY > headerY && _dayNumber.hasMatch(line.text))
          line.centerY,
    ]..sort();
    if (ys.isEmpty) {
      return const [];
    }
    final tolerance = 0.02 * maxY;
    final rows = <double>[];
    var clusterStart = ys.first;
    var clusterSum = ys.first;
    var clusterCount = 1;
    for (final y in ys.skip(1)) {
      if (y - clusterStart <= tolerance) {
        clusterSum += y;
        clusterCount++;
      } else {
        rows.add(clusterSum / clusterCount);
        clusterStart = y;
        clusterSum = y;
        clusterCount = 1;
      }
    }
    rows.add(clusterSum / clusterCount);
    return rows;
  }

  static int? _rowOf(List<double> rows, double y) {
    int? row;
    for (var i = 0; i < rows.length; i++) {
      if (rows[i] <= y) {
        row = i;
      }
    }
    return row;
  }

  static int? _nearestColumn(List<_Column> headers, double x) {
    _Column? best;
    for (final header in headers) {
      if (best == null ||
          (header.centerX - x).abs() < (best.centerX - x).abs()) {
        best = header;
      }
    }
    return best?.index;
  }
}

class _Column {
  const _Column({
    required this.index,
    required this.centerX,
    required this.centerY,
    required this.day,
    required this.month,
  });

  final int index;
  final double centerX;
  final double centerY;
  final int day;
  final int month;
}
