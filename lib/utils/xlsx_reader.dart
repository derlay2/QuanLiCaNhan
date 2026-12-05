import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'app_log.dart';

/// Đọc nội dung các sheet của file .xlsx mà không cần thư viện Excel đầy đủ.
///
/// Mỗi dòng trả về là danh sách ô đã chuyển thành chuỗi. Ô ngày tháng được
/// định dạng thành `dd/MM/yyyy HH:mm` (hoặc `dd/MM/yyyy` nếu không có giờ) để
/// [DeadlineExtractor] nhận diện được.
class XlsxReader {
  XlsxReader._();

  static final _dateFormatCodes = RegExp(r'[dmy]', caseSensitive: false);
  static final _cellRef = RegExp(r'^([A-Z]+)(\d+)$');

  /// Trả về các dòng của mọi sheet, theo thứ tự sheet.
  /// Ném [FormatException] nếu không phải file .xlsx hợp lệ.
  static List<List<String>> readRows(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (error, stackTrace) {
      AppLog.error('xlsx_reader', error, stackTrace);
      throw const FormatException('File không phải .xlsx hợp lệ.');
    }

    final files = {
      for (final file in archive.files)
        if (file.isFile) file.name: file,
    };
    if (!files.containsKey('xl/workbook.xml')) {
      throw const FormatException('File không phải .xlsx hợp lệ.');
    }

    final sharedStrings = _readSharedStrings(files['xl/sharedStrings.xml']);
    final dateStyles = _readDateStyles(files['xl/styles.xml']);

    final sheetNames =
        files.keys
            .where(
              (name) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name),
            )
            .toList()
          ..sort((a, b) => _sheetNumber(a).compareTo(_sheetNumber(b)));

    final rows = <List<String>>[];
    for (final name in sheetNames) {
      final xml = XmlDocument.parse(utf8.decode(files[name]!.readBytes()!));
      for (final row in xml.findAllElements('row')) {
        final cells = <int, String>{};
        for (final cell in row.findElements('c')) {
          final column = _columnIndex(cell.getAttribute('r') ?? '');
          final value = _cellValue(cell, sharedStrings, dateStyles);
          if (column != null && value.isNotEmpty) {
            cells[column] = value;
          }
        }
        if (cells.isEmpty) {
          continue;
        }
        final width = cells.keys.reduce((a, b) => a > b ? a : b) + 1;
        rows.add([for (var i = 0; i < width; i++) cells[i] ?? '']);
      }
    }
    return rows;
  }

  static int _sheetNumber(String name) {
    final match = RegExp(r'sheet(\d+)\.xml$').firstMatch(name);
    return int.parse(match!.group(1)!);
  }

  static List<String> _readSharedStrings(ArchiveFile? file) {
    if (file == null) {
      return const [];
    }
    final xml = XmlDocument.parse(utf8.decode(file.readBytes()!));
    return [
      for (final item in xml.findAllElements('si'))
        item.findAllElements('t').map((t) => t.innerText).join(),
    ];
  }

  /// Trả về tập chỉ số kiểu ô (`s` attribute) là ngày tháng.
  static Set<int> _readDateStyles(ArchiveFile? file) {
    if (file == null) {
      return const {};
    }
    final xml = XmlDocument.parse(utf8.decode(file.readBytes()!));

    final customFormats = <int, String>{
      for (final format in xml.findAllElements('numFmt'))
        int.parse(format.getAttribute('numFmtId') ?? '0'):
            format.getAttribute('formatCode') ?? '',
    };

    final cellXfs = xml.findAllElements('cellXfs');
    final cellFormats = cellXfs.isEmpty
        ? const <XmlElement>[]
        : cellXfs.first.findElements('xf').toList();

    final dates = <int>{};
    for (var index = 0; index < cellFormats.length; index++) {
      final id = int.parse(cellFormats[index].getAttribute('numFmtId') ?? '0');
      final isBuiltinDate = {
        14,
        15,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
        45,
        46,
        47,
      }.contains(id);
      final code = customFormats[id];
      final isCustomDate =
          code != null &&
          !code.contains('"') &&
          _dateFormatCodes.hasMatch(code.replaceAll(RegExp(r'\[[^\]]*\]'), ''));
      if (isBuiltinDate || isCustomDate) {
        dates.add(index);
      }
    }
    return dates;
  }

  static String _cellValue(
    XmlElement cell,
    List<String> sharedStrings,
    Set<int> dateStyles,
  ) {
    final type = cell.getAttribute('t');
    if (type == 'inlineStr') {
      return cell.findAllElements('t').map((t) => t.innerText).join().trim();
    }
    final values = cell.findElements('v');
    final raw = values.isEmpty ? '' : values.first.innerText.trim();
    if (raw.isEmpty) {
      return '';
    }
    switch (type) {
      case 's':
        final index = int.tryParse(raw);
        return index != null && index < sharedStrings.length
            ? sharedStrings[index].trim()
            : '';
      case 'str':
      case 'e':
        return raw;
      case 'b':
        return raw == '1' ? 'TRUE' : 'FALSE';
      default:
        final number = double.tryParse(raw);
        if (number == null) {
          return raw;
        }
        final style = int.tryParse(cell.getAttribute('s') ?? '');
        if (style != null && dateStyles.contains(style)) {
          return _formatSerialDate(number);
        }
        return raw;
    }
  }

  /// Số serial của Excel (ngày tính từ 30/12/1899) -> `dd/MM/yyyy HH:mm`.
  static String _formatSerialDate(double serial) {
    final wholeDays = serial.floor();
    final seconds = ((serial - wholeDays) * 86400).round();
    final date = DateTime(
      1899,
      12,
      30,
    ).add(Duration(days: wholeDays, seconds: seconds));
    String two(int value) => value.toString().padLeft(2, '0');
    final datePart = '${two(date.day)}/${two(date.month)}/${date.year}';
    if (date.hour == 0 && date.minute == 0) {
      return datePart;
    }
    return '$datePart ${two(date.hour)}:${two(date.minute)}';
  }

  static int? _columnIndex(String reference) {
    final match = _cellRef.firstMatch(reference);
    if (match == null) {
      return null;
    }
    var index = 0;
    for (final code in match.group(1)!.codeUnits) {
      index = index * 26 + (code - 64);
    }
    return index - 1;
  }
}
