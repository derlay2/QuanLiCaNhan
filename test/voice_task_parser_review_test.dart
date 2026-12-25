import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/utils/voice_task_parser.dart';

/// Các câu trong bản phản biện vòng 2, cùng thời điểm người phản biện dùng.
void main() {
  // Thứ Năm 24/12/2026, 09:00.
  final now = DateTime(2026, 12, 24, 9);
  ParsedVoiceTask parse(String text) => VoiceTaskParser.parse(text, now: now);

  void expectTask(String input, String title, DateTime? due) {
    final parsed = parse(input);
    expect(parsed.title, title, reason: input);
    expect(parsed.dueDate, due, reason: input);
  }

  test('chi noi ngay thi sang thang sau, noi ca thang moi sang nam sau', () {
    expectTask(
      'Đóng tiền trọ ngày 5',
      'Đóng tiền trọ',
      DateTime(2027, 1, 5, 23, 59),
    );
    expectTask('Nộp bài ngày 20', 'Nộp bài', DateTime(2027, 1, 20, 23, 59));
    expectTask('Nộp bài ngày 28', 'Nộp bài', DateTime(2026, 12, 28, 23, 59));
    expectTask(
      'Bảo vệ đồ án ngày 5 tháng 1',
      'Bảo vệ đồ án',
      DateTime(2027, 1, 5, 23, 59),
    );
    expectTask(
      'Đóng học phí ngày 5 tháng sau',
      'Đóng học phí',
      DateTime(2027, 1, 5, 23, 59),
    );
  });

  test('"mai" la ngay mai hay la ten', () {
    expectTask(
      'Đi chơi với bạn mai 9h',
      'Đi chơi với bạn',
      DateTime(2026, 12, 25, 9),
    );
    expectTask(
      'Gặp Mai lúc 3 giờ chiều',
      'Gặp Mai',
      DateTime(2026, 12, 24, 15),
    );
    expectTask(
      'Đưa bé Mai đi học 7 giờ',
      'Đưa bé Mai đi học',
      DateTime(2026, 12, 25, 7),
    );
    expectTask('Mua hoa mai', 'Mua hoa mai', null);
    expectTask(
      'Gặp chị Mai lúc 10 giờ',
      'Gặp chị Mai',
      DateTime(2026, 12, 24, 10),
    );
    expectTask('Mai họp nhóm 9h', 'Họp nhóm', DateTime(2026, 12, 25, 9));
    expectTask('HỌP NHÓM MAI 9H', 'HỌP NHÓM', DateTime(2026, 12, 25, 9));
    expectTask(
      'Nộp báo cáo mai',
      'Nộp báo cáo',
      DateTime(2026, 12, 25, 23, 59),
    );
  });

  test('ngay khong ton tai thi bao, 29/2 toi nam nhuan', () {
    final invalid = parse('Họp ngày 31/2 lúc 9 giờ');
    expect(invalid.dueDate, isNull);
    expect(invalid.priority, isNull);
    expect(invalid.warning, contains('31/2'));

    final leap = parse('Họp ngày 29/2');
    expect(leap.dueDate, DateTime(2028, 2, 29, 23, 59));
    expect(leap.warning, isNull);
    expect(parse('Họp ngày 29/2/2027').warning, isNotNull);
  });

  test('12 gio dem la 0 gio ngay hom sau', () {
    expectTask(
      'Uống thuốc lúc 12 giờ đêm',
      'Uống thuốc',
      DateTime(2026, 12, 25),
    );
    expectTask(
      'Uống thuốc lúc 12 giờ trưa',
      'Uống thuốc',
      DateTime(2026, 12, 24, 12),
    );
    expectTask('Gọi điện 11 giờ đêm', 'Gọi điện', DateTime(2026, 12, 24, 23));
  });

  test('thu ket hop tuan sau, va dung thu hom nay', () {
    expectTask('Họp thứ 6 tuần sau lúc 9 giờ', 'Họp', DateTime(2027, 1, 1, 9));
    expectTask(
      'Họp tuần sau thứ 2 lúc 9 giờ',
      'Họp',
      DateTime(2026, 12, 28, 9),
    );
    expectTask('Họp lúc 9 giờ tối thứ 5', 'Họp', DateTime(2026, 12, 24, 21));
    expectTask('Họp thứ 5 lúc 8 giờ sáng', 'Họp', DateTime(2026, 12, 31, 8));
    expectTask('Họp thứ 6 lúc 9 giờ', 'Họp', DateTime(2026, 12, 25, 9));
  });

  test('tu thuong khong bi nham thanh thoi gian', () {
    expectTask('Ăn tối với gia đình', 'Ăn tối với gia đình', null);
    expectTask(
      'Đọc sách tối thiểu 30 trang',
      'Đọc sách tối thiểu 30 trang',
      null,
    );
    expectTask('Học chương 3.15', 'Học chương 3.15', null);
    expectTask('Chạy bộ 5-6 km', 'Chạy bộ 5-6 km', null);
    expectTask('Đọc trang 10-12', 'Đọc trang 10-12', null);
    expectTask(
      'Ăn tối với gia đình lúc 7 giờ',
      'Ăn tối với gia đình',
      DateTime(2026, 12, 24, 19),
    );
    expectTask('Họp nhóm 14.30', 'Họp nhóm', DateTime(2026, 12, 24, 14, 30));
    expectTask('Đi ăn tối nay', 'Đi ăn tối', DateTime(2026, 12, 24, 20));
  });

  test('cac cach noi thoi gian pho bien', () {
    expectTask(
      'Nộp đồ án cuối tuần',
      'Nộp đồ án',
      DateTime(2026, 12, 27, 23, 59),
    );
    expectTask(
      'Nộp đồ án cuối tuần sau',
      'Nộp đồ án',
      DateTime(2027, 1, 3, 23, 59),
    );
    expectTask(
      'Nộp đồ án cuối tháng',
      'Nộp đồ án',
      DateTime(2026, 12, 31, 23, 59),
    );
    expectTask(
      'Báo cáo sau 2 tháng nữa',
      'Báo cáo',
      DateTime(2027, 2, 24, 23, 59),
    );
    expectTask('Khám răng 15-1', 'Khám răng', DateTime(2027, 1, 15, 23, 59));
    expectTask('Khám răng 15/1/27', 'Khám răng', DateTime(2027, 1, 15, 23, 59));
    expectTask('Khám răng 15-1 lúc 9h', 'Khám răng', DateTime(2027, 1, 15, 9));
  });

  test('khoang gio co gio ket thuc', () {
    void expectRange(String input, String title, DateTime from, DateTime to) {
      expectTask(input, title, from);
      expect(parse(input).endAt, to, reason: input);
    }

    // Bây giờ đúng 9 giờ nên vẫn là hôm nay.
    expectRange(
      'Họp từ 9 giờ đến 11 giờ',
      'Họp',
      DateTime(2026, 12, 24, 9),
      DateTime(2026, 12, 24, 11),
    );
    expectRange(
      'Họp mai từ 2 giờ đến 4 giờ chiều',
      'Họp',
      DateTime(2026, 12, 25, 14),
      DateTime(2026, 12, 25, 16),
    );
    expectRange(
      'Học nhóm mai 14:00-15:30',
      'Học nhóm',
      DateTime(2026, 12, 25, 14),
      DateTime(2026, 12, 25, 15, 30),
    );
    expectRange(
      'Họp mai từ 10 giờ đến 2 giờ chiều',
      'Họp',
      DateTime(2026, 12, 25, 10),
      DateTime(2026, 12, 25, 14),
    );
    expectRange(
      'Trực mai từ 22h đến 6h',
      'Trực',
      DateTime(2026, 12, 25, 22),
      DateTime(2026, 12, 26, 6),
    );
    expect(parse('Họp lúc 10 giờ').endAt, isNull);
  });

  test('nhieu thu: han dau la ngay gan nhat, kem du cac ngay', () {
    final parsed = parse('Tập gym thứ 2 thứ 4 thứ 6 lúc 6 giờ');
    expect(parsed.title, 'Tập gym');
    expect(parsed.dueDate, DateTime(2026, 12, 25, 6));
    expect(parsed.dueDates, hasLength(3));
  });

  test('muc uu tien', () {
    final fold = parse('Gấp quần áo');
    expect(fold.title, 'Gấp quần áo');
    expect(fold.priority, isNull);

    final important = parse('Việc rất quan trọng: nộp hồ sơ');
    expect(important.title, 'Nộp hồ sơ');
    expect(important.priority, TaskPriority.high);

    expect(parse('Không quan trọng lắm nhưng gấp').priority, TaskPriority.high);
    expect(parse('Dọn nhà, không gấp').priority, TaskPriority.low);
    expect(parse('Dọn nhà, không cần làm ngay').priority, TaskPriority.low);

    final meet = parse('Gap khach hang');
    expect(meet.title, 'Gap khach hang');
    expect(meet.priority, isNull);
  });
}
