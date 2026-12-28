import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/llm_guard.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/spending_forecast.dart';
import 'package:quan_ly_ca_nhan/ai/task_breakdown.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/schedule_action_runner.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_assistant_chat.dart';

import 'test_helpers.dart';

/// Các tình huống trong bản phản biện vòng 4.
void main() {
  // Thứ Sáu 25/12/2026, 09:00.
  final now = DateTime(2026, 12, 25, 9);
  final tasks = [
    TaskModel(
      id: '1',
      title: 'Họp nhóm',
      createdAt: DateTime(2026, 12),
      dueDate: DateTime(2026, 12, 26, 15),
    ),
  ];

  ScheduleReply ask(String text, {List<TaskModel>? among}) =>
      ScheduleChat.reply(
        text,
        among ?? tasks,
        now: now,
        history: const [],
        data: LifeData(tasks: among ?? tasks, expenses: const [], now: now),
      );

  setUpAll(() async {
    useMemoryKeyStore();
    final dir = Directory.systemTemp.createTempSync('review_round4_');
    await LocalDb.init(path: dir.path);
    await ExpenseDb.switchUser('chung');
  });

  group('Lỗi 09: câu phủ định', () {
    for (final text in [
      'đừng hủy họp nhóm',
      'dung huy hop nhom',
      'họp nhóm vẫn như cũ, không hủy',
      'đừng dời họp nhóm sang mai',
      'khỏi dời họp nhóm',
      'không cần phải hủy họp nhóm đâu',
      'đừng bỏ họp nhóm',
    ]) {
      test('"$text" thì giữ nguyên', () {
        final reply = ask(text);
        expect(reply.action, isNull);
        expect(reply.text, contains('giữ nguyên "Họp nhóm"'));
      });
    }

    test('không có việc khớp tên cũng không làm gì', () {
      expect(ask('đừng dời đi bơi sang mai').action, isNull);
      expect(ask('đừng hủy đi bơi').text, isNot(contains('Hủy "')));
    });

    test('vừa phủ định vừa ra lệnh thì hỏi lại', () {
      final reply = ask('đừng hủy họp nhóm, dời sang chủ nhật 15h');
      expect(reply.action, isNull);
      expect(reply.choices, ['move_task', 'cancel_task']);
    });

    test('câu hủy và dời thật vẫn chạy', () {
      for (final text in [
        'hủy họp nhóm',
        'không họp nhóm nữa',
        'thôi bỏ họp nhóm đi',
      ]) {
        expect(ask(text).action?.kind, ScheduleActionKind.cancel, reason: text);
      }
      expect(
        ask('hoãn họp nhóm sang chủ nhật').action?.kind,
        ScheduleActionKind.move,
      );
      // Tên người "Huy" không phải lệnh hủy.
      expect(
        ask('đừng dời họp nhóm với Huy').text,
        contains('giữ nguyên "Họp nhóm"'),
      );
    });

    test('hỏi có nên hủy thì chưa hủy', () {
      expect(ask('có nên hủy họp nhóm không').action, isNull);
    });
  });

  group('Lỗi 10: tiền nhận về', () {
    /// Ghi thu, hoặc để người dùng chọn. Không bao giờ tự đề nghị ghi chi.
    for (final text in [
      'Nam trả mình 500k',
      'mẹ gửi 2 triệu',
      'trả hàng được hoàn 200k',
      'nhặt được 100k',
      'chị Lan chuyển cho mình 300k',
      'Nam trả nợ mình 500k',
      'me gui cho minh 2 trieu',
    ]) {
      test('"$text"', () {
        final reply = ask(text);
        final money = reply.action?.money;
        expect(
          money?.isIncome ?? reply.choices.contains('income'),
          isTrue,
          reason: reply.text,
        );
        expect(ExpenseTextParser.parse(text, now: now).isIncome, isTrue);
      });
    }

    test('tiền mình đưa ra vẫn là chi', () {
      for (final text in [
        'trả Nam 500k',
        'gửi mẹ 2 triệu',
        'em gửi mẹ 2 triệu',
        'mẹ gửi xe 5k',
        'mua áo cho mình 300k',
        'cho mình 1 ly cà phê 30k',
        'nấu cơm cho mình 50k',
        'mình trả tiền điện 500k',
        'tự thưởng mình ly trà sữa 50k',
      ]) {
        expect(
          ExpenseTextParser.parse(text, now: now).isIncome,
          isFalse,
          reason: text,
        );
      }
    });

    testWidgets('hai bên khác nhau thì hiện nút Ghi thu và Ghi chi', (
      tester,
    ) async {
      final text = [
        'Nam trả nợ 500k',
        'em cho con 100k',
      ].firstWhere((text) => ask(text).choices.isNotEmpty);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeAssistantChat(tasks: const [], onChanged: () async {}),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), text);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận'), findsNothing);
      expect(find.widgetWithText(ActionChip, 'Ghi chi'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(ActionChip, 'Ghi thu'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Ghi thu'), findsOneWidget);
      expect(find.text('Xác nhận'), findsOneWidget);
    });
  });

  group('Lỗi 11: dự định và hỏi giá', () {
    for (final text in [
      'định mua áo 300k',
      'có nên mua điện thoại 5tr',
      'giá phở giờ 60k',
      'lương 20tr có đủ sống không',
      'đang tính mua xe 20 triệu',
      'muốn mua tai nghe 700k',
      'mua trà sữa 35k được không',
    ]) {
      test('"$text" thì không đề nghị ghi', () {
        expect(ask(text).action, isNull);
        expect(ask(text).choices, isEmpty);
      });
    }

    test('đã chi thật thì vẫn đề nghị ghi', () {
      for (final text in [
        'mua áo giá 300k',
        'khám định kỳ 500k',
        'gia vị 20k',
        'giá đỗ 10k',
        'cà phê không đường 35k',
        'mua máy tính 15tr',
        'gia hạn netflix 70k',
      ]) {
        final reply = ScheduleChat.reply(
          text,
          tasks,
          now: now,
          history: const [],
          data: LifeData(tasks: tasks, expenses: const [], now: now),
        );
        expect(reply.text, isNot(contains('dự định')), reason: text);
      }
      expect(ask('mua áo giá 300k').action?.money?.amount, 300000);
    });
  });

  group('Lỗi 12: khoản lớn một lần', () {
    var id = 0;
    ExpenseModel spend(DateTime date, int amount, String note) => ExpenseModel(
      id: '${id++}',
      amount: amount,
      categoryId: 'food',
      date: date,
      createdAt: date,
      note: note,
    );
    List<ExpenseModel> daily(int month, int days) => [
      for (var d = 1; d <= days; d++)
        spend(DateTime(2026, month, d), 100000, 'Ăn uống'),
    ];
    final day5 = DateTime(2026, 12, 5, 21);
    final tuition = spend(DateTime(2026, 12, 5), 12000000, 'Học phí');

    test('học phí không bị nhân lên cả tháng', () {
      final all = [
        for (final m in [9, 10, 11]) ...daily(m, 30),
        ...daily(12, 5),
        tuition,
      ];
      final forecast = SpendingForecast.of(all, day5);
      expect(forecast.total, closeTo(15100000, 100000));
      expect(forecast.perDay, closeTo(100000, 3000));
    });

    test('người mới dùng, chưa có tháng trước', () {
      final forecast = SpendingForecast.of([...daily(12, 5), tuition], day5);
      expect(forecast.total, 15100000);
    });

    test('hai khoản lớn không che nhau', () {
      final forecast = SpendingForecast.of([
        ...daily(12, 5),
        tuition,
        spend(DateTime(2026, 12, 4), 15000000, 'Laptop'),
      ], day5);
      expect(forecast.total, 30100000);
    });

    test('khoản lớn của tháng trước không đẩy dự báo tháng này lên', () {
      final forecast = SpendingForecast.of([
        ...daily(11, 30),
        spend(DateTime(2026, 11, 20), 20000000, 'Laptop'),
        ...daily(12, 5),
      ], day5);
      expect(forecast.total, closeTo(3100000, 100000));
    });

    test('đi chợ lớn mỗi tuần là thói quen, vẫn tính', () {
      final forecast = SpendingForecast.of([
        ...daily(12, 21),
        for (final d in [5, 12, 19])
          spend(DateTime(2026, 12, d), 1500000, 'Siêu thị'),
      ], DateTime(2026, 12, 21));
      // 21 ngày đã chi 6,6 triệu, tức khoảng 314k mỗi ngày.
      expect(forecast.perDay, closeTo(314000, 2000));
    });

    test('mới có một khoản thì chưa đủ để nhân lên', () {
      expect(SpendingForecast.of([tuition], day5).total, 12000000);
    });
  });

  group('Lỗi 08: thực hiện lệnh của trợ lý', () {
    // Mỗi test một tài khoản mới, nên không dính dữ liệu của nhau.
    var user = 0;
    setUp(() async {
      user++;
      await LocalDb.switchUser('u$user');
      await ExpenseDb.switchUser('u$user');
    });

    test('thêm một việc, đủ giờ, lặp lại và danh mục', () async {
      final (message: text, undo: _) = await ScheduleActionRunner.run(
        ScheduleAction(
          kind: ScheduleActionKind.add,
          title: 'Học Anh',
          dueDate: DateTime(2026, 12, 26, 8),
          endAt: DateTime(2026, 12, 26, 9, 30),
          recurrence: TaskRecurrence.weekly,
          categoryId: 'study',
        ),
      );
      expect(text, 'Đã thêm "Học Anh".');
      final task = LocalDb.getAllTasks().single;
      expect(task.dueDate, DateTime(2026, 12, 26, 8));
      expect(task.endAt, DateTime(2026, 12, 26, 9, 30));
      expect(task.categoryId, 'study');
      expect(task.recurrenceType, TaskRecurrence.weekly.index);
    });

    test('thêm nhiều ngày thì giờ kết thúc đi theo từng ngày', () async {
      final days = [DateTime(2026, 12, 28, 8), DateTime(2026, 12, 30, 8)];
      final (message: text, undo: _) = await ScheduleActionRunner.run(
        ScheduleAction(
          kind: ScheduleActionKind.add,
          title: 'Tập gym',
          dueDate: days.first,
          endAt: DateTime(2026, 12, 28, 9),
          dueDates: days,
        ),
      );
      expect(text, 'Đã thêm 2 việc "Tập gym".');
      final added = LocalDb.getAllTasks()
        ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
      expect(added.map((t) => t.dueDate), days);
      expect(added.last.endAt, DateTime(2026, 12, 30, 9));
      expect(added.last.categoryId, 'work');
    });

    test('việc không có ngày thì không lặp', () async {
      await ScheduleActionRunner.run(
        const ScheduleAction(
          kind: ScheduleActionKind.add,
          title: 'Mua sách',
          recurrence: TaskRecurrence.daily,
        ),
      );
      final task = LocalDb.getAllTasks().single;
      expect(task.dueDate, isNull);
      expect(task.recurrenceType, 0);
    });

    test('dời rồi hủy đúng việc đã chọn, việc khác giữ nguyên', () async {
      final meeting = await LocalDb.createTask(
        title: 'Họp nhóm',
        dueDate: DateTime(2026, 12, 26, 15),
      );
      final other = await LocalDb.createTask(
        title: 'Họp lớp',
        dueDate: DateTime(2026, 12, 26, 18),
      );
      expect(
        (await ScheduleActionRunner.run(
          ScheduleAction(
            kind: ScheduleActionKind.move,
            title: 'Họp nhóm',
            taskId: meeting.id,
            dueDate: DateTime(2026, 12, 27, 10),
          ),
        )).message,
        'Đã dời "Họp nhóm".',
      );
      expect(LocalDb.getTask(meeting.id)!.dueDate, DateTime(2026, 12, 27, 10));
      expect(LocalDb.getTask(other.id)!.dueDate, DateTime(2026, 12, 26, 18));

      expect(
        (await ScheduleActionRunner.run(
          ScheduleAction(
            kind: ScheduleActionKind.cancel,
            title: 'Họp nhóm',
            taskId: meeting.id,
          ),
        )).message,
        'Đã hủy "Họp nhóm".',
      );
      expect(LocalDb.getAllTasks().map((t) => t.id), [other.id]);
    });

    test('ghi tiền: đúng thu chi, ngày và nhóm mặc định', () async {
      expect(
        (await ScheduleActionRunner.run(
          ScheduleAction(
            kind: ScheduleActionKind.money,
            title: 'Cà phê',
            money: ParsedExpense(
              note: 'Cà phê',
              amount: 35000,
              categoryId: 'food',
              date: DateTime(2026, 12, 24),
            ),
          ),
        )).message,
        'Đã ghi chi 35.000 đ.',
      );
      expect(
        (await ScheduleActionRunner.run(
          const ScheduleAction(
            kind: ScheduleActionKind.money,
            title: 'Nam trả',
            money: ParsedExpense(
              note: 'Nam trả',
              amount: 500000,
              isIncome: true,
            ),
          ),
        )).message,
        'Đã ghi thu 500.000 đ.',
      );
      final saved = ExpenseDb.getAll().toList();
      final coffee = saved.singleWhere((e) => !e.isIncome);
      expect(coffee.amount, 35000);
      expect(coffee.categoryId, 'food');
      expect(coffee.date, DateTime(2026, 12, 24));
      expect(saved.singleWhere((e) => e.isIncome).categoryId, 'other_income');
    });
  });

  group('Lỗi 13: giờ bịa viết bằng chữ', () {
    test('bước chia nhỏ có giờ không nằm trong việc gốc thì bỏ', () {
      expect(
        TaskBreakdown.parse(
          '- Hai giờ chiều họp\n- Đóng gói đồ đạc\n- Gọi xe lúc mười một giờ\n'
          '- Nghỉ hai mươi phút\n- Gọi xe tải',
          title: 'Chuyển nhà',
        ),
        ['Đóng gói đồ đạc', 'Gọi xe tải'],
      );
    });

    test('giờ có trong nguồn thì giữ, dù viết chữ hay số', () {
      expect(LlmGuard.isGrounded('Họp lúc hai giờ chiều', 'Họp 14h'), isTrue);
      expect(
        LlmGuard.isGrounded('Họp lúc 11 giờ', 'Họp lúc mười một giờ'),
        isTrue,
      );
      expect(
        LlmGuard.isGrounded('Nghỉ 25 phút', 'Nghỉ hai mươi lăm phút'),
        isTrue,
      );
      expect(LlmGuard.isGrounded('Chờ một lát', 'Chờ'), isTrue);
    });
  });

  test('Lỗi 20: danh mục của từ nhiều nghĩa', () {
    const cases = {
      'Thuốc lá': 'other_expense',
      'Thuốc trừ sâu': 'shopping',
      'Cà vạt': 'shopping',
      'Bàn ăn': 'shopping',
      'Nước lau sàn': 'shopping',
      'Nước rửa chén': 'shopping',
      'Kem dâu': 'food',
      'Phim chụp răng': 'health',
      'Kem chống nắng': 'shopping',
      // Nghĩa thường gặp không đổi.
      'Thuốc cảm': 'health',
      'Cà phê': 'food',
      'Xem phim': 'entertainment',
      'Đặt bàn ăn tối': 'food',
      'Nước hoa quả': 'food',
    };
    cases.forEach((note, category) {
      expect(
        CategoryLearner.guess(note, isIncome: false, history: const []),
        category,
        reason: note,
      );
    });
  });

  group('Lỗi 21: câu còn hiểu sai', () {
    test('kể cân nặng, chiều cao không phải việc cần làm', () {
      for (final text in [
        'mình nặng 70 ký',
        'tôi cao 1m7',
        'minh nang 70kg',
        'hôm nay mình nặng 65,5 kg',
      ]) {
        final reply = ask(text);
        expect(reply.action, isNull, reason: text);
        expect(reply.text, contains('Lộ trình vận động'), reason: text);
      }
    });

    test('nói về thời tiết không phải việc', () {
      for (final text in ['mai mưa', 'mai trời nắng to', 'chiều nay mưa']) {
        expect(ask(text).action, isNull, reason: text);
      }
      // "mua" gõ không dấu vẫn là mua.
      expect(ask('mai mua áo mưa').action?.kind, ScheduleActionKind.add);
    });

    test('việc đã xong rồi tới việc mới: chỉ thêm việc mới', () {
      final reply = ask('Họp nhóm xong rồi mai đi bơi', among: const []);
      expect(reply.action?.title, 'Đi bơi');
      expect(reply.action?.dueDate?.day, 26);
    });

    test('hỏi còn bao nhiêu ngày', () {
      for (final text in [
        'Còn bao nhiêu ngày đến họp nhóm?',
        'còn mấy ngày nữa tới họp nhóm',
        'Mấy ngày nữa thì họp nhóm?',
      ]) {
        expect(ask(text).text, contains('còn 1 ngày'), reason: text);
      }
      expect(ask('mấy ngày tới có gì?').text, contains('1 việc'));
    });

    test('ngày không có trong lịch thì báo', () {
      expect(ask('Thi ngày 15 tháng 13').text, contains('không có trong lịch'));
    });
  });

  group('"Đổi" và "chuyển"', () {
    test('đổi lịch một việc đang có', () {
      final cases = {
        'đổi lịch họp nhóm sang 27/12 10h': DateTime(2026, 12, 27, 10),
        'doi lich hop nhom sang 27/12 10h': DateTime(2026, 12, 27, 10),
        'đổi giờ họp nhóm thành 27/12 16h': DateTime(2026, 12, 27, 16),
        'dời họp nhóm tới 28/12 9h': DateTime(2026, 12, 28, 9),
        'chuyển họp nhóm sang 27/12 10h': DateTime(2026, 12, 27, 10),
        'đổi họp nhóm 27/12 10h': DateTime(2026, 12, 27, 10),
      };
      cases.forEach((text, due) {
        final action = ask(text).action;
        expect(action?.kind, ScheduleActionKind.move, reason: text);
        expect(action?.taskId, '1', reason: text);
        expect(action?.dueDate, due, reason: text);
      });
    });

    test('chuyển tiền cho người khác là khoản chi', () {
      for (final text in [
        'chuyển khoản cho mẹ 1tr',
        'chuyen khoan cho me 1tr',
        'mình chuyển tiền cho Nam 1tr',
        'chuyển cho chị Lan 1tr',
      ]) {
        final money = ask(text).action?.money;
        expect(money?.amount, 1000000, reason: text);
        expect(money?.isIncome, isFalse, reason: text);
      }
    });

    test('tiền chuyển về phía mình không bị ghi thành chi', () {
      for (final text in [
        'chuyển khoản cho mình 1tr',
        'mẹ chuyển khoản cho mình 1tr',
      ]) {
        final reply = ask(text);
        expect(
          reply.action?.money?.isIncome ?? reply.choices.contains('income'),
          isTrue,
          reason: '$text: ${reply.text}',
        );
      }
    });

    test('việc bắt đầu bằng "đổi", "chuyển" vẫn thêm được', () {
      for (final text in ['đổi dầu xe mai 9h', 'chuyển nhà chủ nhật 8h']) {
        expect(ask(text).action?.kind, ScheduleActionKind.add, reason: text);
      }
    });

    test('dời việc không có trong danh sách vẫn báo không thấy', () {
      for (final text in ['dời đi bơi sang mai', 'chuyển đi bơi sang mai']) {
        final reply = ask(text);
        expect(reply.action, isNull, reason: text);
        expect(reply.text, contains('Không tìm thấy'), reason: text);
      }
    });
  });
}
