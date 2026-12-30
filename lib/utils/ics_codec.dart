import '../models/task_model.dart';
import 'deadline_extractor.dart';

/// Đọc và ghi lịch iCalendar (.ics).
///
/// Đọc: lấy `VEVENT` (theo `DTSTART`) và `VTODO` (theo `DUE`). Chỉ lấy lần xuất
/// hiện đầu tiên của sự kiện lặp lại. Giờ có `Z` được đổi sang giờ máy; giờ có
/// `TZID` hoặc không có múi giờ được coi là giờ địa phương. Ngày không có giờ
/// được coi là hết ngày đó (23:59), giống cách nhập bằng chữ.
///
/// Ghi: mỗi công việc có hạn chót thành một `VTODO`.
class IcsCodec {
  IcsCodec._();

  static const _uidSuffix = 'quanlicanhan';
  static const _maxLineBytes = 75;

  /// Chuyển nội dung .ics thành danh sách công việc có hạn chót trong tương lai.
  static List<DetectedDeadline> parse(String content, {DateTime? now}) {
    final currentTime = now ?? DateTime.now();
    final found = <DetectedDeadline>[];

    for (final component in _components(content)) {
      final isEvent = component.kind == 'VEVENT';
      final isTodo = component.kind == 'VTODO';
      if (!isEvent && !isTodo) {
        continue;
      }
      if (isTodo && _value(component.properties, 'STATUS') == 'COMPLETED') {
        continue;
      }

      final summary = _unescape(
        _value(component.properties, 'SUMMARY') ?? '',
      ).trim();
      final dueProperty = isTodo
          ? component.properties['DUE'] ?? component.properties['DTSTART']
          : component.properties['DTSTART'];
      if (summary.isEmpty || dueProperty == null) {
        continue;
      }

      final due = _parseDate(dueProperty);
      if (due == null || due.isBefore(currentTime)) {
        continue;
      }
      found.add(
        DetectedDeadline(source: summary, title: summary, dueDate: due),
      );
    }
    return found;
  }

  /// Ghi các công việc có hạn chót thành nội dung .ics.
  static String encodeTasks(List<TaskModel> tasks, {DateTime? now}) {
    final stamp = _formatUtc((now ?? DateTime.now()).toUtc());
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Quan Ly Ca Nhan//VI',
      'CALSCALE:GREGORIAN',
    ];

    for (final task in tasks) {
      final due = task.dueDate;
      if (due == null) {
        continue;
      }
      lines
        ..add('BEGIN:VTODO')
        ..add('UID:${task.id}@$_uidSuffix')
        ..add('DTSTAMP:$stamp')
        ..add('SUMMARY:${_escape(task.title)}')
        ..add('DUE:${_formatUtc(due.toUtc())}');
      if (task.isCompleted) {
        lines.add('STATUS:COMPLETED');
        if (task.completedAt != null) {
          lines.add('COMPLETED:${_formatUtc(task.completedAt!.toUtc())}');
        }
      } else {
        lines.add('STATUS:NEEDS-ACTION');
      }
      lines.add('END:VTODO');
    }
    lines.add('END:VCALENDAR');

    final folded = [for (final line in lines) ..._fold(line)];
    return '${folded.join('\r\n')}\r\n';
  }

  // --- Đọc -----------------------------------------------------------------

  static Iterable<_Component> _components(String content) sync* {
    // Nối các dòng bị gập: dòng tiếp theo bắt đầu bằng khoảng trắng hoặc tab.
    final unfolded = <String>[];
    for (final raw in content.split(RegExp(r'\r?\n'))) {
      if ((raw.startsWith(' ') || raw.startsWith('\t')) &&
          unfolded.isNotEmpty) {
        unfolded[unfolded.length - 1] += raw.substring(1);
      } else if (raw.isNotEmpty) {
        unfolded.add(raw);
      }
    }

    // Khối lồng nhau (VALARM trong VEVENT) có thuộc tính riêng, không được làm
    // mất hay ghi đè thuộc tính của khối ngoài.
    final open = <_Component>[];
    for (final line in unfolded) {
      final colon = line.indexOf(':');
      if (colon == -1) {
        continue;
      }
      final name = line.substring(0, colon);
      final value = line.substring(colon + 1);
      final semicolon = name.indexOf(';');
      final key = (semicolon == -1 ? name : name.substring(0, semicolon))
          .toUpperCase();
      final params = semicolon == -1 ? '' : name.substring(semicolon + 1);

      if (key == 'BEGIN') {
        open.add(_Component(value.trim().toUpperCase()));
      } else if (key == 'END') {
        if (open.isNotEmpty) {
          yield open.removeLast();
        }
      } else if (open.isNotEmpty) {
        open.last.properties[key] = _Property(value, params);
      }
    }
  }

  static String? _value(Map<String, _Property> properties, String key) =>
      properties[key]?.value;

  static DateTime? _parseDate(_Property property) {
    final raw = property.value.trim();
    final match = RegExp(
      r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$',
    ).firstMatch(raw);
    if (match == null) {
      return null;
    }

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    // Cả ngày khi giá trị không có phần giờ. Không dò tham số VALUE=DATE, vì
    // chuỗi đó cũng nằm trong VALUE=DATE-TIME (có giờ).
    if (match.group(4) == null) {
      return DateTime(year, month, day, 23, 59);
    }

    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    if (match.group(7) == 'Z') {
      return DateTime.utc(year, month, day, hour, minute).toLocal();
    }
    return DateTime(year, month, day, hour, minute);
  }

  /// Đọc từng cặp escape một lượt, để `\\n` (dấu gạch chéo + n) không bị
  /// hiểu nhầm thành xuống dòng.
  static String _unescape(String value) => value.replaceAllMapped(
    RegExp(r'\\([\\nN,;])'),
    (match) => switch (match.group(1)!) {
      'n' || 'N' => '\n',
      final other => other,
    },
  );

  // --- Ghi -----------------------------------------------------------------

  static String _formatUtc(DateTime utc) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${utc.year.toString().padLeft(4, '0')}${two(utc.month)}'
        '${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }

  static String _escape(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll('\r\n', r'\n')
      .replaceAll('\n', r'\n');

  /// Gập dòng quá 75 byte UTF-8 theo đúng RFC 5545, không cắt giữa ký tự.
  /// Dòng nối tiếp bắt đầu bằng một khoảng trắng.
  static List<String> _fold(String line) {
    final chunks = <StringBuffer>[StringBuffer()];
    var bytes = 0;
    var limit = _maxLineBytes;

    for (final rune in line.runes) {
      final size = _utf8Length(rune);
      if (bytes + size > limit) {
        chunks.add(StringBuffer());
        bytes = 0;
        limit = _maxLineBytes - 1;
      }
      chunks.last.writeCharCode(rune);
      bytes += size;
    }
    return [
      for (var i = 0; i < chunks.length; i++)
        i == 0 ? chunks[i].toString() : ' ${chunks[i]}',
    ];
  }

  static int _utf8Length(int rune) {
    if (rune < 0x80) return 1;
    if (rune < 0x800) return 2;
    if (rune < 0x10000) return 3;
    return 4;
  }
}

class _Property {
  _Property(this.value, this.params);

  final String value;
  final String params;
}

class _Component {
  _Component(this.kind);

  final String kind;
  final Map<String, _Property> properties = {};
}
