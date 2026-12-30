import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/ics_codec.dart';

void main() {
  final now = DateTime(2026, 9, 6, 10, 0);

  test('doc VEVENT va VTODO, bo qua su kien da qua va VTODO da xong', () {
    const ics =
        'BEGIN:VCALENDAR\r\n'
        'BEGIN:VEVENT\r\n'
        'SUMMARY:Họp nhóm\r\n'
        'DTSTART;TZID=Asia/Ho_Chi_Minh:20260907T090000\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'SUMMARY:Cũ rồi\r\n'
        'DTSTART:20260101T090000\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VTODO\r\n'
        'SUMMARY:Nộp báo cáo\r\n'
        'DUE:20260910T170000\r\n'
        'END:VTODO\r\n'
        'BEGIN:VTODO\r\n'
        'SUMMARY:Đã xong\r\n'
        'DUE:20260910T170000\r\n'
        'STATUS:COMPLETED\r\n'
        'END:VTODO\r\n'
        'END:VCALENDAR\r\n';

    final found = IcsCodec.parse(ics, now: now);

    expect(found.map((item) => item.title), ['Họp nhóm', 'Nộp báo cáo']);
    expect(found[0].dueDate, DateTime(2026, 9, 7, 9, 0));
    expect(found[1].dueDate, DateTime(2026, 9, 10, 17, 0));
  });

  test('ngay khong co gio thi het ngay do, gio UTC doi sang gio may', () {
    const ics =
        'BEGIN:VCALENDAR\r\n'
        'BEGIN:VEVENT\r\n'
        'SUMMARY:Nop tien\r\n'
        'DTSTART;VALUE=DATE:20260915\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'SUMMARY:Gio UTC\r\n'
        'DTSTART:20260915T020000Z\r\n'
        'END:VEVENT\r\n'
        'END:VCALENDAR\r\n';

    final found = IcsCodec.parse(ics, now: now);

    expect(found[0].dueDate, DateTime(2026, 9, 15, 23, 59));
    expect(found[1].dueDate, DateTime.utc(2026, 9, 15, 2).toLocal());
  });

  test('dong bi gap va escape duoc doc dung', () {
    const ics =
        'BEGIN:VCALENDAR\r\n'
        'BEGIN:VTODO\r\n'
        'SUMMARY:Mua sữa\\, bánh\\; và\\\\n\r\n'
        ' giữ nguyên\r\n'
        'DUE:20260907T080000\r\n'
        'END:VTODO\r\n'
        'END:VCALENDAR\r\n';

    final found = IcsCodec.parse(ics, now: now);

    // "\\\\n" trong ICS là dấu gạch chéo theo sau bởi chữ n, không phải xuống dòng.
    expect(found.single.title, 'Mua sữa, bánh; và\\ngiữ nguyên');
  });

  test('ghi ra .ics roi doc lai duoc cung ten va han chot', () {
    final task = TaskModel(
      id: '123',
      title: 'Nộp báo cáo; bản cuối, gấp',
      createdAt: now,
      dueDate: DateTime(2026, 9, 10, 17, 0),
    );

    final content = IcsCodec.encodeTasks([task], now: now);
    final found = IcsCodec.parse(content, now: now);

    expect(content, contains('BEGIN:VTODO'));
    expect(content, contains('UID:123@quanlicanhan'));
    expect(found.single.title, 'Nộp báo cáo; bản cuối, gấp');
    expect(found.single.dueDate, DateTime(2026, 9, 10, 17, 0));
  });

  test('dong xuat ra dai hon 75 byte duoc gap va khong cat giua ky tu', () {
    final task = TaskModel(
      id: 'long',
      title: 'Việc ' * 30,
      createdAt: now,
      dueDate: DateTime(2026, 9, 10, 17, 0),
    );

    final content = IcsCodec.encodeTasks([task], now: now);

    for (final line in content.split('\r\n')) {
      if (line.isEmpty) continue;
      expect(line.codeUnits.length <= 75 || line.startsWith(' '), isTrue);
    }
    final found = IcsCodec.parse(content, now: now);
    expect(found.single.title, ('Việc ' * 30).trim());
  });

  test('VALUE=DATE-TIME giữ đúng giờ, chỉ VALUE=DATE mới là cả ngày', () {
    DateTime due(String start) => IcsCodec.parse(
      'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Họp\r\n$start\r\n'
      'END:VEVENT\r\nEND:VCALENDAR\r\n',
    ).single.dueDate;

    final eight = DateTime(2099, 1, 5, 8);
    expect(due('DTSTART;VALUE=DATE-TIME:20990105T080000'), eight);
    expect(
      due('DTSTART;TZID=Asia/Ho_Chi_Minh;VALUE=DATE-TIME:20990105T080000'),
      eight,
    );
    expect(
      due('DTSTART;VALUE=DATE-TIME:20990105T010000Z'),
      DateTime.utc(2099, 1, 5, 1).toLocal(),
    );
    expect(due('DTSTART;VALUE=DATE:20990105'), DateTime(2099, 1, 5, 23, 59));
    expect(due('DTSTART:20990105'), DateTime(2099, 1, 5, 23, 59));
  });
}
