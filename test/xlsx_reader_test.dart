import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/utils/deadline_extractor.dart';
import 'package:quan_ly_ca_nhan/utils/xlsx_reader.dart';

const _ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';

/// Số serial Excel của một thời điểm (tính từ 30/12/1899).
double _serial(DateTime date) =>
    date.difference(DateTime(1899, 12, 30)).inMilliseconds / 86400000;

/// Tạo một file .xlsx tối thiểu gồm một sheet.
Uint8List _buildXlsx(String sheetXml) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        'xl/workbook.xml',
        utf8.encode(
          '<workbook xmlns="$_ns"><sheets>'
          '<sheet name="Sheet1" sheetId="1"/></sheets></workbook>',
        ),
      ),
    )
    ..addFile(
      ArchiveFile.bytes('xl/worksheets/sheet1.xml', utf8.encode(sheetXml)),
    )
    ..addFile(
      ArchiveFile.bytes(
        'xl/sharedStrings.xml',
        utf8.encode('<sst xmlns="$_ns"><si><t>Nộp báo cáo</t></si></sst>'),
      ),
    )
    ..addFile(
      ArchiveFile.bytes(
        'xl/styles.xml',
        utf8.encode(
          '<styleSheet xmlns="$_ns"><cellXfs count="2">'
          '<xf numFmtId="0"/><xf numFmtId="14"/></cellXfs></styleSheet>',
        ),
      ),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  // Chu nhat 06/09/2026, 10:00.
  final now = DateTime(2026, 9, 6, 10, 0);
  final deadline = DateTime(2026, 12, 10, 17, 0);

  test('doc o chuoi, o ngay thang va o inline', () {
    final bytes = _buildXlsx(
      '<worksheet xmlns="$_ns"><sheetData>'
      '<row r="1">'
      '<c r="A1" t="s"><v>0</v></c>'
      '<c r="B1" s="1"><v>${_serial(deadline)}</v></c>'
      '</row>'
      '<row r="2"><c r="A2" t="inlineStr"><is><t>Mua sua ngay mai</t></is></c></row>'
      '</sheetData></worksheet>',
    );

    final rows = XlsxReader.readRows(bytes);

    expect(rows, [
      ['Nộp báo cáo', '10/12/2026 17:00'],
      ['Mua sua ngay mai'],
    ]);
  });

  test('nhan dien hach chot tu cac dong trong sheet', () {
    final bytes = _buildXlsx(
      '<worksheet xmlns="$_ns"><sheetData>'
      '<row r="1">'
      '<c r="A1" t="s"><v>0</v></c>'
      '<c r="C1" s="1"><v>${_serial(deadline)}</v></c>'
      '</row>'
      '<row r="2"><c r="A2" t="inlineStr"><is><t>Ghi chu chung</t></is></c></row>'
      '</sheetData></worksheet>',
    );

    final found = DeadlineExtractor.extractFromRows(
      XlsxReader.readRows(bytes),
      now: now,
    );

    expect(found, hasLength(1));
    expect(found.single.title, 'Nộp báo cáo');
    expect(found.single.dueDate, deadline);
  });

  test('file khong phai xlsx nem FormatException', () {
    expect(
      () => XlsxReader.readRows(Uint8List.fromList(utf8.encode('hello'))),
      throwsA(isA<FormatException>()),
    );
  });
}
