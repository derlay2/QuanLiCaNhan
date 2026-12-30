import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/utils/assignment_reader.dart';
import 'package:quan_ly_ca_nhan/utils/calendar_image_parser.dart';

OcrLine _at(String text, double cx, double cy, {double width = 80}) => OcrLine(
  text: text,
  left: cx - width / 2,
  top: cy - 10,
  right: cx + width / 2,
  bottom: cy + 10,
);

List<OcrLine> _list(List<String> texts) => [
  for (var i = 0; i < texts.length; i++)
    _at(texts[i], 300, 40.0 + i * 40, width: 500),
];

void main() {
  final now = DateTime(2026, 12, 30, 8);
  AssignmentReader read(List<OcrLine> lines) =>
      AssignmentReader.read(lines, now: now);
  List<String> titles(AssignmentReader image, String name) => [
    for (final task in image.forPerson(name)) task.title,
  ];

  group('mỗi dòng một việc', () {
    final sample = _list([
      'PHÂN CÔNG NHÓM 3',
      'Minh: Viết phần mở đầu trước 17h ngày 02/01',
      'Lan: Vẽ biểu đồ lớp trước 20h ngày 03/01',
      'Long: Kiểm thử ứng dụng lúc 14h ngày 04/01',
      'Khoa: Làm slide thuyết trình trước 21h ngày 05/01',
      'Cả nhóm: Họp duyệt lần cuối lúc 9h ngày 06/01',
      'Mọi người hoàn thành đúng hạn nhé!',
    ]);

    test('tìm đủ tên và chỉ giữ việc của mình cùng việc chung', () {
      final image = read(sample);
      expect(image.names, ['Minh', 'Lan', 'Long', 'Khoa']);
      expect(image.shouldAsk, isTrue);
      expect(image.everything, hasLength(5));
      final mine = image.forPerson('Minh');
      expect(mine.map((t) => t.title), [
        'Viết phần mở đầu',
        'Họp duyệt lần cuối',
      ]);
      expect(mine.map((t) => t.dueDate), [
        DateTime(2027, 1, 2, 17),
        DateTime(2027, 1, 6, 9),
      ]);
    });

    test('tên mất dấu hoặc viết thường vẫn khớp', () {
      final image = read(
        _list([
          'Tuấn: Viết báo cáo 17h ngày 02/01',
          'Hương: Làm slide 20h ngày 03/01',
        ]),
      );
      expect(image.namesMatching('tuan'), ['Tuấn']);
      expect(titles(image, 'tuan'), ['Viết báo cáo']);
      expect(image.knows('Phong'), isFalse);
    });

    test('một việc giao cho hai người', () {
      final image = read(
        _list([
          'Minh, Lan: Viết báo cáo 17h ngày 02/01',
          'Khoa và Long: Làm slide 20h ngày 03/01',
        ]),
      );
      expect(image.names, ['Minh', 'Lan', 'Khoa', 'Long']);
      expect(titles(image, 'Lan'), ['Viết báo cáo']);
      expect(titles(image, 'Long'), ['Làm slide']);
    });

    test('hai người trùng tên thì ra cả hai để chọn', () {
      final image = read(
        _list([
          'Minh Anh: Viết báo cáo 17h ngày 02/01',
          'Lê Minh: Làm slide 20h ngày 03/01',
        ]),
      );
      expect(image.namesMatching('Minh'), ['Minh Anh', 'Lê Minh']);
      expect(titles(image, 'Lê Minh'), ['Làm slide']);
    });

    test('tên đứng riêng, việc ở các dòng dưới', () {
      final image = read(
        _list([
          'Minh:',
          '- Viết báo cáo 17h ngày 02/01',
          '- In tài liệu 9h ngày 03/01',
          'Lan:',
          '- Làm slide 20h ngày 03/01',
        ]),
      );
      expect(titles(image, 'Minh'), ['Viết báo cáo', 'In tài liệu']);
      expect(titles(image, 'Lan'), ['Làm slide']);
    });

    test('dòng dài bị ngắt đôi vẫn thuộc đúng người', () {
      final image = read(
        _list([
          'Minh: Viết phần mở đầu và kết luận',
          'trước 17h ngày 02/01',
          'Lan: Làm slide 20h ngày 03/01',
        ]),
      );
      expect(image.forPerson('Minh').single.dueDate, DateTime(2027, 1, 2, 17));
      expect(titles(image, 'Lan'), ['Làm slide']);
    });

    test('ảnh không có tên người thì không hỏi', () {
      for (final texts in [
        ['Thứ hai: Nộp báo cáo 17h ngày 02/01', 'Hạn: 20h ngày 03/01'],
        ['Nộp báo cáo 17h ngày 02/01', 'Họp nhóm 20h ngày 03/01'],
        ['Lưu ý: Nộp bài 17h ngày 02/01', 'Môn: Toán thi 8h ngày 03/01'],
      ]) {
        expect(read(_list(texts)).shouldAsk, isFalse, reason: '$texts');
      }
      expect(read(const []).shouldAsk, isFalse);
    });
  });

  test('bảng có cột tên', () {
    const x = [40.0, 160.0, 400.0, 700.0];
    List<OcrLine> row(List<String> cells, double y) => [
      for (var i = 0; i < cells.length; i++)
        _at(cells[i], x[i], y, width: i == 2 ? 220 : 60),
    ];
    final image = read([
      ...row(['STT', 'Họ tên', 'Công việc', 'Hạn'], 40),
      ...row(['1', 'Minh', 'Viết báo cáo', '17h 02/01'], 100),
      ...row(['2', 'Lan', 'Làm slide', '20h 03/01'], 160),
      ...row(['3', 'Minh', 'In tài liệu', '9h 04/01'], 220),
      ...row(['4', 'Cả nhóm', 'Họp duyệt', '9h 06/01'], 280),
    ]);
    expect(image.names, ['Minh', 'Lan']);
    expect(titles(image, 'Minh'), ['Viết báo cáo', 'In tài liệu', 'Họp duyệt']);
    expect(image.forPerson('Lan').first.dueDate, DateTime(2027, 1, 3, 20));
    expect(image.everything, hasLength(4));
  });

  test('bảng bị gộp ô: "STT Họ tên" và "1 Minh"', () {
    final image = read([
      _at('STT Họ tên', 150, 40, width: 220),
      _at('Công việc', 400, 40, width: 120),
      _at('Hạn chót', 700, 40),
      _at('1 Minh', 130, 100, width: 180),
      _at('Viết báo cáo', 420, 100, width: 200),
      _at('17h 02/01', 700, 100),
      _at('2', 50, 160, width: 20),
      _at('Lan', 190, 160),
      _at('Làm slide', 400, 160, width: 160),
      _at('20h 03/01', 700, 160),
    ]);
    expect(image.names, ['Minh', 'Lan']);
    expect(titles(image, 'Minh'), ['Viết báo cáo']);
    expect(image.forPerson('Lan').single.dueDate, DateTime(2027, 1, 3, 20));
  });

  test('lịch dạng ô', () {
    const x = <double>[200, 400, 600, 800, 1000, 1200, 1400];
    final image = read([
      for (var i = 0; i < 7; i++)
        _at('${i == 6 ? 'CN' : 'T${i + 2}'} ${i + 4}/1', x[i], 100),
      for (var i = 0; i < 7; i++) _at('${i + 4}', x[i], 140),
      for (var i = 0; i < 7; i++) _at('${i + 11}', x[i], 380),
      _at('8am Minh trực lab', 200, 180),
      _at('3pm Lan trực lab', 600, 180),
      _at('8am Lan trực lab', 400, 420),
      _at('9am Gọi điện', 1000, 420),
    ]);
    expect(image.names, ['Minh', 'Lan']);
    final lan = image.forPerson('Lan');
    expect(lan.map((t) => t.dueDate), [
      DateTime(2027, 1, 6, 15),
      DateTime(2027, 1, 12, 8),
    ]);
    expect(lan.first.title, 'Trực lab');
  });
}
