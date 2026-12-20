import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/utils/calendar_image_parser.dart';

/// Dòng chữ giả lập với tâm tại (cx, cy), kích thước cố định.
OcrLine _line(String text, double cx, double cy) => OcrLine(
  text: text,
  left: cx - 40,
  top: cy - 10,
  right: cx + 40,
  bottom: cy + 10,
);

/// Lưới một tuần đầu (T2 28/3 đến CN 3/4) và tuần kế tiếp, toạ độ theo kiểu ảnh lịch.
List<OcrLine> _grid() {
  const columnX = <double>[200, 400, 600, 800, 1000, 1200, 1400];
  const headers = [
    'T2 28/3',
    'T3 29/3',
    'T4 30/3',
    'T5 31/3',
    'T6 1/4',
    'T7 2/4',
    'CN 3/4',
  ];
  const week1 = ['28', '29', '30', '31', '1', '2', '3'];
  const week2 = ['4', '5', '6', '7', '8', '9', '10'];
  return [
    for (var i = 0; i < 7; i++) _line(headers[i], columnX[i], 100),
    for (var i = 0; i < 7; i++) _line(week1[i], columnX[i], 140),
    for (var i = 0; i < 7; i++) _line(week2[i], columnX[i], 380),
  ];
}

void main() {
  // Ngày hiện tại trong năm 2026: tiêu đề "28/3" được hiểu là 28/03/2026.
  final now = DateTime(2026, 4, 1);

  test('tim theo ten thi ra dung ngay cua o chua ten do', () {
    final lines = [..._grid(), _line('Nguyễn Văn Bảy', 600, 170)];

    final found = CalendarImageParser.forPerson(
      lines,
      'Nguyễn Văn Bảy',
      now: now,
    );

    expect(found, hasLength(1));
    expect(found.single.dueDate, DateTime(2026, 3, 30, 9));
    expect(found.single.title, 'Nguyễn Văn Bảy');
  });

  test('biet danh khong dau van khop va sap xep theo ngay', () {
    final lines = [
      ..._grid(),
      _line('Nguyễn Văn Bảy', 600, 170),
      _line('Bảy họp', 200, 420),
    ];

    final found = CalendarImageParser.forPerson(lines, 'bay', now: now);

    expect(found.map((d) => d.dueDate), [
      DateTime(2026, 3, 30, 9),
      DateTime(2026, 4, 4, 9),
    ]);
  });

  test('gio trong ten su kien duoc tach ra va dung lam gio han', () {
    final lines = [..._grid(), _line('11am Gọi điện chăm', 1400, 200)];

    final found = CalendarImageParser.forPerson(lines, 'goi', now: now);

    expect(found.single.dueDate, DateTime(2026, 4, 3, 11));
    expect(found.single.title, 'Gọi điện chăm');
  });

  test('nam ghi tren anh duoc uu tien hon ngay hom nay', () {
    final lines = [
      ..._grid(),
      _line('3:43pm 28-03-2022', 1000, 620),
      _line('Nguyễn Văn Bảy', 600, 170),
    ];

    final found = CalendarImageParser.forPerson(lines, 'bay', now: now);

    expect(found.single.dueDate, DateTime(2022, 3, 30, 9));
  });

  test('khong co ten khop thi khong tra ve gi', () {
    final lines = [..._grid(), _line('Nguyễn Văn Bảy', 600, 170)];

    expect(
      CalendarImageParser.forPerson(lines, 'Trần Quốc Hoàn', now: now),
      isEmpty,
    );
  });

  test('anh khong co tieu de thu thi khong doan duoc ngay', () {
    final lines = [_line('Nguyễn Văn Bảy', 600, 170)];

    expect(CalendarImageParser.forPerson(lines, 'bay', now: now), isEmpty);
  });
}
