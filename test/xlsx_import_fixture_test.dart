import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/utils/deadline_extractor.dart';
import 'package:quan_ly_ca_nhan/utils/xlsx_reader.dart';

/// File .xlsx thật (tạo bằng openpyxl, có ô ngày kiểu date và ô văn bản),
/// dùng để kiểm tra luồng nhập Excel từ đầu đến cuối.
void main() {
  final now = DateTime(2026, 12, 6, 12);

  test('nhap file xlsx that: ten cong viec, han chot va cac sheet', () {
    final bytes = File('test/fixtures/hoc_tap.xlsx').readAsBytesSync();
    final found = DeadlineExtractor.extractFromRows(
      XlsxReader.readRows(bytes),
      now: now,
    );

    expect(found.map((item) => item.title), [
      'Nộp báo cáo thực tập',
      'Đóng tiền học phí',
      'Họp nhóm',
      'Nộp bài tập lớn',
      'Gọi mẹ',
    ]);
    expect(found.map((item) => item.dueDate), [
      DateTime(2026, 12, 10, 17),
      DateTime(2026, 12, 15, 23, 59),
      DateTime(2026, 12, 12, 9),
      DateTime(2026, 12, 20, 23, 59),
      DateTime(2026, 12, 25, 19),
    ]);
  });
}
