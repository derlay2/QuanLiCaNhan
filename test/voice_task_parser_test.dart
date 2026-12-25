import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/utils/voice_task_parser.dart';

void main() {
  // Chu nhat 06/09/2026, 10:00.
  final now = DateTime(2026, 9, 6, 10, 0);

  test('tach ngay mai va gio khoi noi dung', () {
    final parsed = VoiceTaskParser.parse(
      'Mua sua ngay mai luc 8 gio 30',
      now: now,
    );

    expect(parsed.title, 'Mua sua');
    expect(parsed.dueDate, DateTime(2026, 9, 7, 8, 30));
  });

  test('ngay da qua khi khong ghi nam thi hieu la nam sau', () {
    final parsed = VoiceTaskParser.parse(
      'Bảo vệ đồ án ngày 5 tháng 1 lúc 8 giờ',
      now: now,
    );

    expect(parsed.title, 'Bảo vệ đồ án');
    expect(parsed.dueDate, DateTime(2027, 1, 5, 8));
  });

  test('ngày không tồn tại như 31/2 không bị đổi thành ngày khác', () {
    final parsed = VoiceTaskParser.parse('Họp ngày 31/2 lúc 9 giờ', now: now);

    expect(parsed.dueDate?.month, isNot(3));
    expect(parsed.dueDate?.day, isNot(3));
  });

  test('"mai" sau chữ chị là tên người, không phải ngày mai', () {
    final parsed = VoiceTaskParser.parse(
      'Gặp chị Mai lúc 3 giờ chiều',
      now: now,
    );

    expect(parsed.title, 'Gặp chị Mai');
    expect(parsed.dueDate, DateTime(2026, 9, 6, 15));
  });

  test('tach ngay thang va mac dinh cuoi ngay', () {
    final parsed = VoiceTaskParser.parse(
      'Nop bao cao ngay 15 thang 9',
      now: now,
    );

    expect(parsed.title, 'Nop bao cao');
    expect(parsed.dueDate, DateTime(2026, 9, 15, 23, 59));
    expect(parsed.priority, isNull);
  });

  test('nhan dien gio viet bang chu va gio ruoi', () {
    final parsed = VoiceTaskParser.parse(
      'Hop ngay mai luc tam gio ruoi',
      now: now,
    );

    expect(parsed.title, 'Hop');
    expect(parsed.dueDate, DateTime(2026, 9, 7, 8, 30));
  });

  test('khong co ngay gio thi giu nguyen noi dung', () {
    final parsed = VoiceTaskParser.parse('Doc sach', now: now);

    expect(parsed.title, 'Doc sach');
    expect(parsed.dueDate, isNull);
    expect(parsed.hasSuggestions, isFalse);
  });

  test('trong 3 tieng nua: hen sau 3 tieng va uu tien cao', () {
    final parsed = VoiceTaskParser.parse('báo cáo trong 3 tiếng nữa', now: now);

    expect(parsed.title, 'Báo cáo');
    expect(parsed.dueDate, DateTime(2026, 9, 6, 13, 0));
    expect(parsed.priority, TaskPriority.high);
    expect(parsed.priorityInferred, isTrue);
  });

  test('khoang thoi gian viet bang chu va nua tieng', () {
    expect(
      VoiceTaskParser.parse('gọi điện sau nửa tiếng', now: now).dueDate,
      DateTime(2026, 9, 6, 10, 30),
    );
    expect(
      VoiceTaskParser.parse('uống thuốc một tiếng rưỡi nữa', now: now).dueDate,
      DateTime(2026, 9, 6, 11, 30),
    );
    expect(
      VoiceTaskParser.parse('nộp bài 3 ngày nữa', now: now).dueDate,
      DateTime(2026, 9, 9, 23, 59),
    );
  });

  test('gio co dau va buoi chieu', () {
    final parsed = VoiceTaskParser.parse('Họp nhóm lúc 3 giờ chiều', now: now);

    expect(parsed.title, 'Họp nhóm');
    expect(parsed.dueDate, DateTime(2026, 9, 6, 15, 0));
  });

  test('buoi va ngay: toi nay, sang mai', () {
    expect(
      VoiceTaskParser.parse('xem phim tối nay', now: now).dueDate,
      DateTime(2026, 9, 6, 20, 0),
    );
    expect(
      VoiceTaskParser.parse('chạy bộ 6 giờ sáng mai', now: now).dueDate,
      DateTime(2026, 9, 7, 6, 0),
    );
  });

  test('thu trong tuan va gio kem', () {
    final parsed = VoiceTaskParser.parse(
      'Đi khám thứ 3 lúc 9 giờ kém 15',
      now: now,
    );

    expect(parsed.title, 'Đi khám');
    expect(parsed.dueDate, DateTime(2026, 9, 8, 8, 45));
  });

  test('tu khoa uu tien va bo khoi tieu de', () {
    final high = VoiceTaskParser.parse('Sửa lỗi server gấp', now: now);
    expect(high.title, 'Sửa lỗi server');
    expect(high.priority, TaskPriority.high);
    expect(high.priorityInferred, isFalse);

    final low = VoiceTaskParser.parse('Dọn tủ sách khi rảnh', now: now);
    expect(low.title, 'Dọn tủ sách');
    expect(low.priority, TaskPriority.low);

    // Noi ro "khong gap" thi khong suy ra uu tien cao du han chot gan.
    final notUrgent = VoiceTaskParser.parse(
      'tưới cây trong 1 tiếng nữa, không gấp',
      now: now,
    );
    expect(notUrgent.priority, TaskPriority.low);
  });

  test('bao thuc va nhac nho', () {
    final alarm = VoiceTaskParser.parse(
      'Đặt báo thức dậy tập thể dục 5 giờ 30 sáng mai',
      now: now,
    );
    expect(alarm.useAlarm, isTrue);
    expect(alarm.title, 'Dậy tập thể dục');
    expect(alarm.dueDate, DateTime(2026, 9, 7, 5, 30));

    final reminder = VoiceTaskParser.parse(
      'Nhắc tôi mua quà lúc 17:30',
      now: now,
    );
    expect(reminder.useAlarm, isFalse);
    expect(reminder.title, 'Mua quà');
    expect(reminder.dueDate, DateTime(2026, 9, 6, 17, 30));
  });

  test('lap lai hang ngay', () {
    final parsed = VoiceTaskParser.parse(
      'Uống vitamin 8 giờ sáng hàng ngày',
      now: now,
    );

    expect(parsed.recurrence, TaskRecurrence.daily);
    expect(parsed.title, 'Uống vitamin');
    expect(parsed.dueDate, DateTime(2026, 9, 7, 8, 0));
  });

  test('gio da qua trong ngay thi chuyen sang ngay mai', () {
    expect(
      VoiceTaskParser.parse('Gọi mẹ lúc 7 giờ', now: now).dueDate,
      DateTime(2026, 9, 7, 7, 0),
    );
  });
}
