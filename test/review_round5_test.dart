import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/habit_engine.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/personal_memory.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/ai/spending_forecast.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/ai/task_money.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';

import 'test_helpers.dart';

/// Các lỗi trong vòng phản biện thứ 5.
void main() {
  final now = DateTime(2026, 12, 25, 9);
  var id = 0;
  ExpenseModel spend(
    DateTime date,
    int amount,
    String note, [
    String category = 'bills',
  ]) => ExpenseModel(
    id: '${id++}',
    amount: amount,
    categoryId: category,
    date: date,
    createdAt: date,
    note: note,
  );

  group('Lỗi 09: con số không phải lúc nào cũng là tiền', () {
    TaskExpense? offer(String title) => TaskMoney.suggest(
      TaskModel(id: title, title: title, createdAt: now),
      history: const [],
      now: now,
    );

    for (final title in [
      'Đi bộ 10000 bước',
      'Học 1000 từ vựng',
      'Chạy 5000 mét',
      'Chạy bộ 10k',
      'Viết bài 2.000 từ',
      'Báo cáo doanh thu 500 triệu',
      'Lập kế hoạch bán hàng 50 triệu',
      'Tìm phòng trọ dưới 3tr',
      'Hủy đơn hàng 300k',
      'Tiết kiệm 5tr',
    ]) {
      test('"$title" thì không hỏi', () => expect(offer(title), isNull));
    }

    for (final (title, amount) in [
      ('Vay ngân hàng 50tr', 50000000),
      ('Xin mẹ 1tr', 1000000),
      ('Đòi Nam 500k', 500000),
      ('Đòi nợ anh Tuấn 2tr', 2000000),
    ]) {
      test('"$title" là tiền vào', () {
        expect(offer(title)?.isIncome, isTrue);
        expect(offer(title)?.amount, amount);
      });
    }

    for (final (title, amount) in [
      ('Đóng tiền điện 500k', 500000),
      ('Ăn tối với Lan 300k', 300000),
      ('Đóng tiền internet 199.000', 199000),
      ('Xem phim 180k', 180000),
      ('Xin giấy phép kinh doanh 500k', 500000),
      ('Trả nợ anh Tuấn 1tr', 1000000),
    ]) {
      test('"$title" vẫn hỏi ghi chi', () {
        expect(offer(title)?.isIncome, isFalse);
        expect(offer(title)?.amount, amount);
      });
    }
  });

  group('Trợ lý', () {
    final tasks = [
      TaskModel(
        id: '1',
        title: 'Họp nhóm',
        createdAt: now,
        dueDate: DateTime(2026, 12, 26, 15),
      ),
    ];

    // Câu phủ định sai thì hủy mất việc, nên phải đúng cả khi mạng nơ-ron
    // không nạp được.
    for (final withModel in [true, false]) {
      final mode = withModel ? 'có mạng nơ-ron' : 'chỉ có luật';
      group(mode, () {
        setUp(
          () => SentenceModel.instance = withModel
              ? SentenceModel.fromBytes(
                  ByteData.sublistView(
                    File(SentenceModel.asset).readAsBytesSync(),
                  ),
                )
              : null,
        );
        tearDown(() => SentenceModel.instance = null);

        ScheduleReply say(String text) => ScheduleChat.reply(
          text,
          tasks,
          now: now,
          history: const [],
          data: LifeData(tasks: tasks, expenses: const [], now: now),
        );

        for (final text in [
          'khoan hủy họp nhóm',
          'khoan hãy hủy họp nhóm',
          'khoan dời họp nhóm',
          'đừng có mà hủy họp nhóm',
          'ai bảo hủy họp nhóm',
          'cấm hủy họp nhóm',
          'họp nhóm vẫn giữ nguyên',
          'giữ nguyên họp nhóm nhé',
          'mình đâu có hủy họp nhóm',
          'khoan huy hop nhom',
        ]) {
          test('lỗi 11: "$text" thì giữ việc lại', () {
            final reply = say(text);
            expect(reply.action, isNull);
            expect(reply.text, contains('giữ nguyên "Họp nhóm"'));
          });
        }

        for (final text in [
          'hủy họp nhóm đi',
          'huỷ họp nhóm',
          'xoá họp nhóm',
        ]) {
          test('lỗi 11: "$text" thì vẫn hủy', () {
            expect(say(text).action?.kind, ScheduleActionKind.cancel);
          });
        }

        for (final text in [
          'chưa trả tiền điện 500k',
          'không mua áo 300k nữa',
          'suýt mua áo 300k',
          'áo 300k đắt quá',
          'để dành 5tr mua xe',
          'quên chưa đóng tiền nước 150k',
          'thôi khỏi mua giày 800k',
          'chua tra tien nha 3tr',
        ]) {
          test('lỗi 12: "$text" thì chưa ghi', () {
            expect(say(text).action, isNull);
            expect(say(text).choices, isEmpty);
          });
        }

        for (final text in [
          'hôm qua mệt rã rời',
          'tối qua ngủ 5 tiếng',
          'mình 25 tuổi',
          'hôm nay mệt quá',
        ]) {
          test('lỗi 22: "$text" không thành việc', () {
            expect(say(text).action, isNull);
          });
        }

        for (final text in [
          'mai 9h đi khám răng',
          'chiều mai đón con lúc 5h',
        ]) {
          test('"$text" vẫn thành việc', () {
            expect(say(text).action?.kind, ScheduleActionKind.add);
          });
        }

        for (final text in [
          'mua áo 300k đắt quá',
          'mua trà sữa không đường 45k',
          'không ngờ ăn trưa hết 200k',
          'trả tiền điện 500k rồi',
          'quên ghi cà phê 35k',
          'suýt quên trả tiền điện 500k',
        ]) {
          test('"$text" vẫn ghi chi', () {
            final money = ExpenseTextParser.parse(text, now: now);
            expect(money.isIncome, isFalse);
            expect(ExpenseTextParser.isNotPaidYet(text), isFalse);
          });
        }

        for (final text in ['vay Nam 2tr', 'mượn chị Hoa 500k', 'bố cho 1tr']) {
          test('lỗi 12: "$text" là tiền vào', () {
            expect(say(text).action?.money?.isIncome, isTrue);
          });
        }
      });
    }

    test('cho vay và trả nợ vẫn là tiền ra', () {
      for (final text in [
        'cho Nam vay 2tr',
        'trả nợ Nam 2tr',
        'muon mua ao 300k',
        'mua vay 300k',
        'trả lãi vay 500k',
      ]) {
        expect(
          ExpenseTextParser.parse(text, now: now).isIncome,
          isFalse,
          reason: text,
        );
      }
    });
  });

  group('Lỗi 13: người mới mua một món lớn', () {
    test('đôi giày 1tr ngày 5 không nhân lên cả tháng', () {
      final forecast = SpendingForecast.of([
        for (var d = 1; d <= 5; d++)
          spend(DateTime(2026, 12, d), 100000, 'Ăn $d', 'food'),
        spend(DateTime(2026, 12, 5), 1000000, 'Giày', 'shopping'),
      ], DateTime(2026, 12, 5, 20));
      expect(forecast.total, 4100000);
      expect(forecast.perDay, 100000);
    });

    test('hai món lớn cùng lúc cũng vậy', () {
      final forecast = SpendingForecast.of([
        for (var d = 1; d <= 5; d++)
          spend(DateTime(2026, 12, d), 100000, 'Ăn $d', 'food'),
        spend(DateTime(2026, 12, 3), 800000, 'Áo khoác', 'shopping'),
        spend(DateTime(2026, 12, 5), 1000000, 'Giày', 'shopping'),
      ], DateTime(2026, 12, 5, 20));
      expect(forecast.perDay, 100000);
    });
  });

  group('Có kho dữ liệu', () {
    var user = 0;
    setUpAll(() async {
      useMemoryKeyStore();
      await LocalDb.init(
        path: Directory.systemTemp.createTempSync('round5_').path,
      );
    });
    setUp(() async => LocalDb.switchUser('v5_${user++}'));

    final rent = [
      for (final m in [9, 10, 11])
        spend(DateTime(2026, m, 5), 3000000, 'Tien tro'),
      spend(DateTime(2026, 12, 3), 4000000, 'Thue nha moi'),
    ];

    test('lỗi 20: báo thôi trả thì không chừa tiền trọ cũ nữa', () async {
      final before = SpendingForecast.of(rent, now);
      expect(before.upcomingFixed, 3000000);
      expect(before.upcoming.single.note, 'Tien tro');

      await before.upcoming.single.end(now: now);
      final after = SpendingForecast.of(rent, now);
      expect(after.upcomingFixed, 0);
      // Tiền trọ cũ cũng không được tính vào mức chi hằng ngày.
      expect(after.perDay, lessThanOrEqualTo(before.perDay));
      expect(after.spent, 4000000);
    });

    test('lỗi 20: thôi trả thì cũng thôi nhắc đóng', () async {
      List<Suggestion> bills() => HabitEngine.financeSuggestions(
        HabitInput(
          tasks: const [],
          expenses: rent.take(3).toList(),
          now: now,
          monthlyBudget: 0,
        ),
      ).where((s) => s.type == SuggestionType.billReminder).toList();
      expect(bills(), hasLength(1));
      await SpendingForecast.of(rent, now).upcoming.single.end(now: now);
      expect(bills(), isEmpty);
    });

    test('lỗi 20: trả lại khoản đó thì app tính lại', () async {
      await SpendingForecast.of(rent, now).upcoming.single.end(now: now);
      final later = [
        ...rent,
        for (final m in [1, 2])
          spend(DateTime(2027, m, 5), 3000000, 'Tien tro'),
      ];
      expect(
        SpendingForecast.of(
          later,
          DateTime(2027, 3, 2),
        ).upcoming.map((cost) => cost.note),
        contains('Tien tro'),
      );
    });

    test('lỗi 10: nhớ việc xong ngoài trang chính, mỗi việc một lần', () async {
      await PersonalMemory.askMoneyLater('a');
      await PersonalMemory.askMoneyLater('b');
      await PersonalMemory.askMoneyLater('a');
      expect(PersonalMemory.waitingForMoney(), ['a', 'b']);
      await PersonalMemory.doneAskingMoney('a');
      expect(PersonalMemory.waitingForMoney(), ['b']);
    });
  });
}
