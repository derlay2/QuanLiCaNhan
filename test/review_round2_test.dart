import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/ai/llm_guard.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/task_categorizer.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/focus_session.dart';
import 'package:quan_ly_ca_nhan/services/local_assistant_llm.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/home_widget_snapshot.dart';
import 'package:quan_ly_ca_nhan/utils/ics_codec.dart';
import 'package:quan_ly_ca_nhan/utils/urgency_words.dart';

/// Các tình huống trong bản phản biện vòng 2.
void main() {
  // Thứ Năm 24/12/2026, 09:00.
  final now = DateTime(2026, 12, 24, 9);

  group('Chi tiêu', () {
    ParsedExpense parse(String text) => ExpenseTextParser.parse(text, now: now);

    test('thu hay chi theo dong tu', () {
      const spending = [
        'Trả lương nhân viên 5tr',
        'Trả lãi ngân hàng 2tr',
        'Nhận hàng shopee 200k',
        'Mua hoa hồng 100k',
        'Cho em lì xì 100k',
        'Lương thực 200k',
        'Biếu bố mẹ 500k',
        'Mua áo được tặng khăn 300k',
        'Thưởng cho nhân viên 1tr',
        'Gửi xe 5k',
      ];
      const earning = [
        'Bán xe cũ 5tr',
        'Được bạn trả nợ 200k',
        'Hoàn tiền shopee 100k',
        'Nhận lương 15tr',
        'Lương tháng 12 15tr',
        'Mẹ cho 500k',
        'Thưởng tết 2tr',
        'Cho thuê nhà 5tr',
        'Lãi ngân hàng 200k',
      ];
      for (final text in spending) {
        expect(parse(text).isIncome, isFalse, reason: text);
      }
      for (final text in earning) {
        expect(parse(text).isIncome, isTrue, reason: text);
      }
    });

    test('nguoi dung chon thu hay chi thi theo nguoi dung', () {
      final parsed = ExpenseTextParser.parse('Cà phê 35k', isIncome: true);
      expect(parsed.isIncome, isTrue);
      expect(parsed.amount, 35000);
    });

    test('cac cach viet so tien', () {
      const amounts = {
        'Gửi xe 500đ': 500,
        'Điện 1tr25': 1250000,
        'Ăn trưa 1tr250': 1250000,
        'Xăng 1tr2': 1200000,
        '5 triệu rưỡi tiền nhà': 5500000,
        'Cà phê 35k, bánh mì 20k': 55000,
        'Áo 200k, giảm 50k': 150000,
        'Hai mươi nghìn gửi xe': 20000,
        'Hai muoi nghin gui xe': 20000,
        'Ăn cưới năm trăm nghìn': 500000,
        'Tiền nhà một triệu hai': 1200000,
        'Tiền nhà ba triệu năm trăm nghìn': 3500000,
        'Tiền nhà 5 triệu 200 nghìn': 5200000,
        'Tiền nhà 2,5 triệu': 2500000,
        'Trà đá 35k5': 35500,
        'Lương tháng 12': null,
      };
      amounts.forEach((text, amount) {
        expect(parse(text).amount, amount, reason: text);
      });
      expect(parse('Cà phê 35k, bánh mì 20k').note, 'Cà phê, bánh mì');
    });

    test('danh muc va ngay', () {
      expect(parse('Về quê 500k').categoryId, isNot('transport'));
      expect(parse('Vé xe 500k').categoryId, 'transport');

      final lunch = parse('Ăn trưa 45k ngày 20/12');
      expect(lunch.date, DateTime(2026, 12, 20));
      expect(lunch.amount, 45000);
      expect(lunch.note, 'Ăn trưa');
      expect(parse('Ăn trưa 45k ngày 28').date, DateTime(2026, 11, 28));
      expect(parse('Ăn trưa 45k 28/12').date, DateTime(2025, 12, 28));
    });
  });

  test('danh muc cong viec', () {
    expect(TaskCategorizer.suggest('Họp phụ huynh'), 'personal');
    expect(TaskCategorizer.suggest('Luyện tập thể thao'), 'health');
    expect(TaskCategorizer.suggest('Học bơi'), 'health');
    expect(TaskCategorizer.suggest('Thi công nhà'), 'work');
    expect(TaskCategorizer.suggest('Học tiếng Anh'), 'study');
  });

  test('tu khan va phu dinh', () {
    for (final title in [
      'Chưa xong, làm ngay',
      'Không được trễ, khẩn',
      'Gọi điện ngay cho sếp',
    ]) {
      expect(UrgencyWords.hasUrgentWord(title), isTrue, reason: title);
    }
    for (final title in [
      'Mua khan giay',
      'Gấp quần áo',
      'Không cần làm ngay',
      'Dọn nhà ngay cạnh',
      'Gap khach hang',
    ]) {
      expect(UrgencyWords.hasUrgentWord(title), isFalse, reason: title);
    }
  });

  group('Trợ lý', () {
    ExpenseModel spend(int amount, DateTime date, [String category = 'food']) =>
        ExpenseModel(
          id: '$amount-$date',
          amount: amount,
          categoryId: category,
          date: date,
          createdAt: date,
        );
    TaskModel task(String title, DateTime due) =>
        TaskModel(id: title, title: title, createdAt: now, dueDate: due);

    final tasks = [
      task('Nộp báo cáo', DateTime(2026, 12, 25, 17)),
      task('Họp nhóm', DateTime(2026, 12, 24, 15)),
    ];
    final data = LifeData(
      tasks: tasks,
      now: now,
      expenses: [
        spend(900000, DateTime(2026, 11, 10)),
        spend(70000, DateTime(2026, 12, 23)),
        spend(60000, DateTime(2026, 12, 21), 'transport'),
        spend(40000, DateTime(2026, 12, 2)),
      ],
    );
    String? ask(String question) =>
        LifeAssistant.answerDirectly(question, data);

    test('dung ky duoc hoi', () {
      expect(
        ask('Tháng trước tôi chi bao nhiêu?'),
        startsWith('Tháng trước bạn đã chi 900.000 đ'),
      );
      expect(ask('Hôm qua tôi chi bao nhiêu?'), 'Hôm qua bạn đã chi 70.000 đ.');
      expect(
        ask('Tuần này tôi chi bao nhiêu?'),
        startsWith('Tuần này bạn đã chi 130.000 đ'),
      );
      expect(
        ask('Tháng này tôi chi bao nhiêu?'),
        startsWith('Tháng này bạn đã chi 170.000 đ'),
      );
      expect(
        ask('Tháng 11 tôi chi bao nhiêu?'),
        startsWith('Tháng 11/2026 bạn đã chi 900.000 đ'),
      );
      expect(
        ask('Ngày 23/12 tôi chi bao nhiêu?'),
        'Ngày 23/12/2026 bạn đã chi 70.000 đ.',
      );
      expect(
        ask('Năm ngoái tôi chi bao nhiêu?'),
        'Năm ngoái không có khoản chi nào.',
      );
      expect(
        ask('Tháng này chi bao nhiêu cho di chuyển?'),
        'Tháng này bạn đã chi 60.000 đ cho Di chuyển.',
      );
      expect(ask('Quý này tôi chi bao nhiêu?'), contains('chỉ tính được'));
    });

    test('hoi tien trong tuan o trang chinh khong ra danh sach viec', () {
      final reply = ScheduleChat.reply(
        'Tuần này tôi chi bao nhiêu?',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.text, contains('130.000 đ'));
    });

    test('chi/chị, tạp/tập', () {
      for (final text in [
        'Gặp chị Lan lúc mấy giờ?',
        'Tạp hóa hôm nay mở không?',
      ]) {
        final answer = ask(text);
        expect(answer ?? '', isNot(contains('đã chi')), reason: text);
        expect(answer ?? '', isNot(contains('sức khỏe')), reason: text);
      }
    });

    ScheduleAction? action(String text) =>
        ScheduleChat.reply(text, tasks, now: now, data: data).action;

    test('cau dat lich khong bi hieu la cau hoi', () {
      final market = action('Đi chợ với chị Hoa 5h chiều mai')!;
      expect(market.title, 'Đi chợ với chị Hoa');
      expect(market.dueDate, DateTime(2026, 12, 25, 17));
      expect(
        action('Lưu tập tin báo cáo ngày mai 9h')!.dueDate,
        DateTime(2026, 12, 25, 9),
      );
      final client = action('Họp khách tuần sau lúc 9 giờ thứ 2')!;
      expect(client.title, 'Họp khách');
      expect(client.dueDate, DateTime(2026, 12, 28, 9));
      expect(
        action('Họp khách mai từ 9 giờ đến 11 giờ')!.endAt,
        DateTime(2026, 12, 25, 11),
      );
    });

    test('hoi viec ngay mai va tuan sau', () {
      expect(
        ScheduleChat.reply('Mai có việc gì?', tasks, now: now, data: data).text,
        contains('Nộp báo cáo'),
      );
      expect(
        ScheduleChat.reply('Lịch tuần sau', tasks, now: now, data: data).text,
        contains('Không có việc nào'),
      );
    });

    test('ngay khong ton tai thi noi ro', () {
      final reply = ScheduleChat.reply(
        'Họp khách 31/2 lúc 9 giờ',
        tasks,
        now: now,
        data: data,
      );
      expect(reply.action, isNull);
      expect(reply.text, contains('không có trong lịch'));
    });
  });

  test('bo chan bia bat so tien, so luong, ngay viet chu va trang thai', () {
    const source =
        'Họp nhóm 21/2 lúc 15:00. Chi tháng này 100.000 đ. Còn 3 việc.';
    for (final text in [
      'Bạn đã chi 9.000.000 đ',
      'Bạn còn 50 việc',
      'Họp lúc 8 giờ ngày 5 tháng 1',
      'Họp ngày 1/2',
      'Họp nhóm đã bị hủy',
      'Họp lúc 3 giờ sáng',
    ]) {
      expect(LlmGuard.isGrounded(text, source), isFalse, reason: text);
    }
    for (final text in [
      'Bạn đã chi 100 nghìn',
      'Bạn còn 3 việc',
      'Họp nhóm ngày 21 tháng 2 lúc 3 giờ chiều',
      '1. Họp nhóm lúc 15h',
    ]) {
      expect(LlmGuard.isGrounded(text, source), isTrue, reason: text);
    }
  });

  test('nhap .ics co VALARM long ben trong', () {
    const content =
        'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Họp khách\r\n'
        'BEGIN:VALARM\r\nTRIGGER:-PT15M\r\nSUMMARY:Nhắc\r\nEND:VALARM\r\n'
        'DTSTART:20270105T090000\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
    final found = IcsCodec.parse(content, now: now);
    expect(found.single.title, 'Họp khách');
    expect(found.single.dueDate, DateTime(2027, 1, 5, 9));
  });

  test('dong ho tap trung theo gio that ke ca khi app bi tam dung', () {
    var clock = now;
    final session = FocusSession(
      workMinutes: 25,
      restMinutes: 5,
      clock: () => clock,
    )..start();
    clock = clock.add(const Duration(minutes: 10));
    expect(session.tick(), isFalse);
    expect(session.remainingSeconds, 15 * 60);
    clock = clock.add(const Duration(minutes: 17));
    expect(session.tick(), isTrue);
    expect(session.phase, FocusPhase.rest);
    expect(session.remainingSeconds, 3 * 60);
  });

  test('so viec trong ngu canh do code dem', () {
    final data = LifeData(
      tasks: [
        for (final title in ['Họp nhóm', 'Nộp báo cáo'])
          TaskModel(id: title, title: title, createdAt: now),
      ],
      expenses: const [],
      now: now,
    );
    final source = LifeAssistant.contextFor(data, 'Tôi còn mấy việc?');
    expect(LlmGuard.isGrounded('Bạn còn 2 việc chưa xong.', source), isTrue);
    expect(LlmGuard.isGrounded('Bạn còn 50 việc.', source), isFalse);
  });

  test('bat khoa ung dung thi widget khong lo noi dung', () {
    final data = LifeData(
      tasks: [TaskModel(id: '1', title: 'Khám bệnh', createdAt: now)],
      expenses: [
        ExpenseModel(
          id: 'e',
          amount: 70000,
          categoryId: 'food',
          date: now,
          createdAt: now,
        ),
      ],
      now: now,
    );
    final open = '${HomeWidgetSnapshot.fromData(data).toJson()}';
    expect(open, allOf(contains('Khám bệnh'), contains('70.000')));
    final locked = HomeWidgetSnapshot.fromData(data, hideDetails: true);
    expect(locked.openCount, 1);
    expect(
      '${locked.toJson()}',
      isNot(anyOf(contains('Khám bệnh'), contains('70.000'))),
    );
  });

  test('BMI nhac moc 23 cho nguoi chau A', () {
    String? label(double weight) => HealthCoach.createPlan(
      HealthProfile(
        heightCm: 170,
        weightKg: weight,
        age: 30,
        gender: HealthGender.man,
      ),
    ).bmiLabel;
    expect(label(65), 'Trong khoảng tham khảo người lớn');
    expect(label(69), contains('23 cho người châu Á'));
    expect(label(75), 'Cao hơn khoảng tham khảo người lớn');
  });

  test('ma SHA-256 cua tep model', () async {
    final dir = Directory.systemTemp.createTempSync('sha_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/a.bin')..writeAsStringSync('abc');
    expect(
      await LocalAssistantLlm.sha256OfFile(file.path),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(LocalAssistantLlm.modelUrl, isNot(contains('/main/')));
  });
}
