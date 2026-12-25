import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/ai/llm_guard.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/utils/voice_task_parser.dart';

/// Các tình huống trong bản phản biện vòng 3.
void main() {
  // Thứ Năm 24/12/2026, 09:00.
  final now = DateTime(2026, 12, 24, 9);

  group('Số tiền', () {
    ParsedExpense parse(String text) => ExpenseTextParser.parse(text, now: now);

    test('so luong dung sau so tien khong bi cong vao', () {
      const cases = {
        'Phở 35 nghìn 2 tô': (35000, 'Phở 2 tô'),
        'Bia 20k 5 lon': (20000, 'Bia 5 lon'),
        'Tiền nhà 3 triệu 2 tháng': (3000000, 'Tiền nhà 2 tháng'),
        'Tiền nhà 3 triệu 2': (3200000, 'Tiền nhà'),
        'Tiền nhà 3tr2 tháng này': (3200000, 'Tiền nhà tháng này'),
        'Tiền nhà 3 triệu 2, điện 200k': (3400000, 'Tiền nhà, điện'),
      };
      cases.forEach((text, expected) {
        final parsed = parse(text);
        expect((parsed.amount, parsed.note), expected, reason: text);
      });
    });

    test('nhan so luong, tru giam gia, cong nhieu khoan', () {
      const cases = {
        'Cà phê 35k x 2': 70000,
        'Cà phê 35kx2': 70000,
        '2 x 35k cà phê': 70000,
        'Cà phê 35000 x 2': 70000,
        'Taxi 120k giảm 20k': 100000,
        'Áo 200k giảm 10%': 180000,
        'Áo giảm 50k còn 150k': 150000,
        'Đưa 500k thối 50k': 450000,
        'Mua 3 cái 50k tổng 150k': 150000,
        'Ship 30k đơn 450k': 480000,
        'Cà phê 35k bánh mì 20k': 55000,
        'Nạp 100k được 120k': 100000,
        'Cọc 500k thuê nhà 5tr': 500000,
        'Trả nợ 500k còn 200k': 500000,
        'Giảm giá 50k': 50000,
        'Tiền nước 80 nghìn 500': 80500,
        'Sữa 30k x2 bánh 20k': 80000,
        'Trà đá 5k x 3 người': 15000,
      };
      cases.forEach((text, amount) {
        expect(parse(text).amount, amount, reason: text);
      });
    });

    test('trung so la thu, mua ve so la chi giai tri', () {
      for (final text in ['Vé số trúng 5tr', 'Mua vé số trúng 5tr']) {
        expect(parse(text).isIncome, isTrue, reason: text);
      }
      final ticket = parse('Mua vé số 20k');
      expect(ticket.isIncome, isFalse);
      expect(ticket.categoryId, 'entertainment');
    });

    test('rut tien khong phai khoan chi, tru khi nguoi dung chon', () {
      expect(parse('Rút tiền 1tr').isTransfer, isTrue);
      expect(parse('rut tien 1tr').isTransfer, isTrue);
      expect(parse('Phí rút tiền 3k').isTransfer, isFalse);
      final chosen = ExpenseTextParser.parse('Rút tiền 1tr', isIncome: false);
      expect(chosen.isTransfer, isFalse);
      expect(chosen.isIncome, isFalse);
    });
  });

  group('Ngày giờ', () {
    ParsedVoiceTask parse(String text) => VoiceTaskParser.parse(text, now: now);

    test('thang khong co that thi bao, khong tu doi nam', () {
      final parsed = parse('Thi ngày 15 tháng 13');
      expect(parsed.dueDate, isNull);
      expect(parsed.warning, contains('không có trong lịch'));
    });

    test('doc dung ngay gio va giu ten viec gon', () {
      final cases = {
        'Họp thứ 5 tuần này': (DateTime(2026, 12, 24, 23, 59), 'Họp'),
        'Họp thứ 7 tuần này lúc 9h': (DateTime(2026, 12, 26, 9), 'Họp'),
        'Họp thứ 5 tuần sau': (DateTime(2026, 12, 31, 23, 59), 'Họp'),
        'Sinh nhật mẹ 10 tháng 3': (
          DateTime(2027, 3, 10, 23, 59),
          'Sinh nhật mẹ',
        ),
        'Gọi khách sau 15h': (DateTime(2026, 12, 24, 15), 'Gọi khách'),
        'Gọi khách sau 3h chiều': (DateTime(2026, 12, 24, 15), 'Gọi khách'),
        'Gọi khách sau 3 tiếng': (DateTime(2026, 12, 24, 12), 'Gọi khách'),
        'Gọi khách sau 2h nữa': (DateTime(2026, 12, 24, 11), 'Gọi khách'),
        'Họp lớp 5/3': (DateTime(2027, 3, 5, 23, 59), 'Họp lớp'),
        'Họp phòng 5/3 ngày 6/3': (
          DateTime(2027, 3, 6, 23, 59),
          'Họp phòng 5/3',
        ),
        'Nghỉ lễ từ 30/12 đến 2/1': (
          DateTime(2026, 12, 30, 23, 59),
          'Nghỉ lễ từ 30/12 đến 2/1',
        ),
        'Trực từ thứ 2 đến thứ 6': (
          DateTime(2026, 12, 28, 23, 59),
          'Trực từ thứ 2 đến thứ 6',
        ),
      };
      cases.forEach((text, expected) {
        final parsed = parse(text);
        expect((parsed.dueDate, parsed.title), expected, reason: text);
      });
    });

    test('so luong, so nha va ky han khong phai ngay', () {
      for (final text in [
        'Đi Đà Lạt 3 ngày 2 đêm',
        'Đóng tiền kỳ 2 tháng 3',
        'Khám thai 3 tháng 1 lần',
      ]) {
        final parsed = parse(text);
        expect(parsed.dueDate, isNull, reason: text);
        expect(parsed.title, text);
      }
      final visit = parse('Số nhà 12/5 gặp khách mai 9h');
      expect(visit.dueDate, DateTime(2026, 12, 25, 9));
      expect(visit.title, 'Số nhà 12/5 gặp khách');
    });

    test('cau mo ho thi noi ro thay vi am tham doan', () {
      final room = parse('Họp phòng 5/3');
      expect(room.dueDate, isNull);
      expect(room.title, 'Họp phòng 5/3');
      expect(room.warning, contains('ngày 5/3'));
      expect(parse('Nghỉ lễ từ 30/12 đến 2/1').warning, contains('ngày đầu'));
      expect(parse('Họp thứ 2 tuần này').warning, contains('đã qua'));
      expect(parse('Trả góp 10 tháng 3 triệu').dueDate, isNull);
    });

    test('nhieu thu tao moi ngay mot viec, lap hang tuan', () {
      for (final text in [
        'Tập gym thứ 2 thứ 4 thứ 6 lúc 6 giờ',
        'Tập gym thứ 2, 4, 6 lúc 6 giờ',
        'Tập gym thứ 2 4 6 lúc 6 giờ',
        'Tập gym thứ hai, tư và sáu lúc 6 giờ',
      ]) {
        final parsed = parse(text);
        expect(parsed.title, 'Tập gym', reason: text);
        expect(parsed.dueDates, [
          DateTime(2026, 12, 25, 6),
          DateTime(2026, 12, 28, 6),
          DateTime(2026, 12, 30, 6),
        ], reason: text);
        expect(parsed.recurrence, TaskRecurrence.weekly, reason: text);
        expect(parsed.warning, isNull, reason: text);
      }
      final once = parse('Tập gym thứ 2 và chủ nhật tuần sau');
      expect(once.dueDates, hasLength(2));
      expect(once.recurrence, isNull);
    });

    test('so dung sau thu khong phai luc nao cung la thu', () {
      expect(parse('Họp thứ 2, 3h chiều').dueDate, DateTime(2026, 12, 28, 15));
      expect(parse('Họp thứ 2 3 giờ chiều').dueDates, isEmpty);
      expect(parse('Ăn tiệc thứ 2, 5 người').dueDates, isEmpty);
    });

    test('cau chi co muc uu tien thi giu lai lam ten viec', () {
      final parsed = parse('Không quan trọng lắm nhưng gấp');
      expect(parsed.title, 'Không quan trọng lắm nhưng gấp');
      expect(parsed.priority, TaskPriority.high);
    });
  });

  group('Trợ lý', () {
    TaskModel task(String id, String title, DateTime due) =>
        TaskModel(id: id, title: title, createdAt: now, dueDate: due);
    final tasks = [
      task('1', 'Gặp chị Lan', DateTime(2026, 12, 25, 15)),
      task('2', 'Họp nhóm', DateTime(2026, 12, 26, 9)),
    ];
    ExpenseModel spent(int amount, DateTime date) => ExpenseModel(
      id: '$amount$date',
      amount: amount,
      isIncome: false,
      categoryId: 'food',
      date: date,
      createdAt: date,
    );
    final data = LifeData(
      tasks: tasks,
      expenses: [
        spent(300000, DateTime(2026, 12, 3)),
        spent(200000, DateTime(2026, 11, 3)),
      ],
      now: now,
    );
    String ask(String text) =>
        ScheduleChat.reply(text, tasks, now: now, data: data).text;

    test('tra loi cau hoi ve cac viec da luu', () {
      expect(
        ask('Gặp chị Lan lúc mấy giờ?'),
        contains('Thứ Sáu 25/12 lúc 15:00'),
      );
      expect(ask('gap chi lan luc may gio'), contains('15:00'));
      expect(ask('Khi nào họp nhóm?'), contains('Thứ Bảy 26/12 lúc 09:00'));
      expect(ask('Thứ 7 có việc gì?'), contains('09:00 Họp nhóm'));
      expect(ask('Ngày kia có gì?'), contains('Họp nhóm'));
      expect(ask('25/12 có việc gì?'), contains('Gặp chị Lan'));
      expect(ask('Chủ nhật có việc gì?'), contains('không có'));
      expect(ask('Khi nào khám răng?'), contains('không thấy việc nào'));
    });

    test('so sanh chi tieu hai ky', () {
      final answer = ask('Tháng này chi nhiều hơn tháng trước không?');
      expect(answer, contains('300.000 đ'));
      expect(answer, contains('200.000 đ'));
      expect(answer, contains('nhiều hơn 100.000 đ'));
      expect(answer, contains('chưa hết'));
      expect(
        ask('Tháng 11 chi ít hơn tháng 12 không?'),
        contains('ít hơn 100.000 đ'),
      );
    });

    test('huy viec bang mot phan ten, van phai xac nhan', () {
      final reply = ScheduleChat.reply('Hủy họp', tasks, now: now, data: data);
      expect(reply.action?.kind, ScheduleActionKind.cancel);
      expect(reply.action?.taskId, '2');
      final both = [...tasks, task('3', 'Họp lớp', DateTime(2026, 12, 27))];
      expect(
        ScheduleChat.reply('Hủy họp', both, now: now, data: data).action,
        isNull,
      );
    });

    test('them lich nhieu buoi qua tro ly', () {
      final reply = ScheduleChat.reply(
        'Thêm Tập gym thứ 2, 4, 6 lúc 6 giờ',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.text, startsWith('Thêm 3 việc "Tập gym" lúc 06:00, lặp'));
      expect(reply.action?.dueDates, hasLength(3));
      expect(reply.action?.recurrence, TaskRecurrence.weekly);
    });
  });

  group('Bộ chặn bịa', () {
    const source =
        'Họp nhóm 21/2 lúc 15:00. Chi tháng này 100.000 đ. Còn 3 việc.';

    test('chan cau sai khong dung chu so', () {
      for (final text in [
        'Bạn đã chi chín triệu',
        'Bạn đã chi 3 đồng',
        'Họp nhóm dời sang tuần sau',
        'Họp với sếp Tuấn',
        'Bạn còn năm việc',
        'Còn 3 ngày nữa là họp nhóm',
        'Họp nhóm vào thứ sáu',
      ]) {
        expect(LlmGuard.isGrounded(text, source), isFalse, reason: text);
      }
    });

    test('van nhan cau dung', () {
      for (final text in [
        'Bạn còn ba việc.',
        'Bạn đã chi 100 nghìn trong tháng này.',
        'Bạn đã chi một trăm nghìn tháng này.',
        'Họp nhóm lúc 3 giờ chiều ngày 21/2.',
        'Việc cần làm: Họp nhóm.',
      ]) {
        expect(LlmGuard.unmatchedTokens(text, source), isEmpty, reason: text);
      }
    });
  });
}
