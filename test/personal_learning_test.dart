import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/ai/late_risk.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/personal_head.dart';
import 'package:quan_ly_ca_nhan/ai/personal_memory.dart';
import 'package:quan_ly_ca_nhan/ai/routine_engine.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/ai/task_categorizer.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/screens/learned_screen.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_assistant_chat.dart';

import 'test_helpers.dart';

const _intent = PersonalMemory.intentHead;

/// Hive ghi tệp thật nên lần bấm phải chạy ngoài đồng hồ giả của test widget,
/// không thì khóa ghi không bao giờ được nhả và test sau bị treo.
Future<void> _tapAndSave(WidgetTester tester, Finder finder) async {
  await tester.runAsync(() async {
    await tester.tap(finder);
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pumpAndSettle();
}

void main() {
  final now = DateTime(2026, 12, 25, 9);
  late Directory dir;
  var user = 0;

  setUpAll(() async {
    useMemoryKeyStore();
    dir = Directory.systemTemp.createTempSync('personal_test_');
    await LocalDb.init(path: dir.path);
  });

  // Mỗi test một tài khoản mới, nên không dính dữ liệu của nhau.
  setUp(() async {
    user++;
    await LocalDb.switchUser('u$user');
    await ExpenseDb.switchUser('u$user');
  });

  ExpenseModel expense(
    String note,
    String category, {
    int daysAgo = 0,
    DateTime? createdAt,
  }) {
    final date = now.subtract(Duration(days: daysAgo));
    return ExpenseModel(
      id: '$note$category$daysAgo',
      amount: 50000,
      categoryId: category,
      note: note,
      date: date,
      createdAt: createdAt ?? date,
    );
  }

  ScheduleReply reply(String text, {String? correctIntent}) =>
      ScheduleChat.reply(
        text,
        const [],
        now: now,
        data: LifeData(tasks: const [], expenses: const [], now: now),
        history: const [],
        correctIntent: correctIntent,
      );

  group('Học danh mục thu chi', () {
    String? guess(String note, List<ExpenseModel> history) =>
        CategoryLearner.predict(
          note,
          isIncome: false,
          history: history,
        )?.categoryId;

    test('học có dấu thì nhận ra cả khi gõ không dấu, và ngược lại', () {
      final history = [
        for (var i = 0; i < 4; i++) expense('Quán Tám Béo', 'food', daysAgo: i),
        for (var i = 0; i < 4; i++) expense('tiem Ut', 'shopping', daysAgo: i),
      ];
      expect(guess('tam beo', history), 'food');
      expect(guess('Tiệm Út', history), 'shopping');
    });

    test('các từ luôn đi cùng nhau được hiện thành một cụm', () {
      final words = CategoryLearner.learnedWords([
        for (var i = 0; i < 3; i++) expense('Cô Ba', 'education', daysAgo: i),
        for (var i = 0; i < 2; i++) expense('Cà phê', 'food', daysAgo: i),
      ]);
      expect(words.map((w) => w.display), ['cô ba', 'cà phê']);
      expect(words.first.words, ['co', 'ba']);
    });

    test('sửa một lần là nhớ ngay ghi chú đó', () {
      final history = [expense('Cô Ba', 'education')];
      expect(guess('co ba', history), 'education');
    });

    test('theo kịp khi thói quen thay đổi', () {
      final history = [
        for (var i = 0; i < 40; i++)
          expense('cà phê Trung', 'food', daysAgo: 90 + i * 4),
        for (var i = 0; i < 20; i++)
          expense('cà phê họp', 'education', daysAgo: i * 2),
      ];
      expect(guess('cà phê', history), 'education');
    });

    test(
      'từ đã bảo quên thì không học từ khoản cũ, nhưng học lại được',
      () async {
        final old = [
          for (var i = 1; i < 5; i++) expense('Highland', 'food', daysAgo: i),
          for (var i = 1; i < 5; i++) expense('grab', 'transport', daysAgo: i),
        ];
        expect(
          CategoryLearner.learnedWords(old).map((w) => w.display),
          containsAll(['highland', 'grab']),
        );
        await PersonalMemory.forget(
          PersonalMemory.wordTopic('highland'),
          now: now,
        );
        expect(
          CategoryLearner.learnedWords(old).map((w) => w.display),
          isNot(contains('highland')),
        );
        expect(guess('highland', old), isNull);
        final after = now.add(const Duration(hours: 1));
        expect(
          guess('highland', [
            ...old,
            expense('Highland', 'entertainment', createdAt: after),
          ]),
          'entertainment',
        );
      },
    );
  });

  group('Trợ lý học từ lần sửa', () {
    const slang = 'bay 35k cho Tám Béo';

    test('sửa ý định thì làm đúng ngay, và nhớ cho câu cùng kiểu', () async {
      expect(
        reply(slang, correctIntent: 'income').action!.money!.isIncome,
        isTrue,
      );
      await PersonalMemory.learn(_intent, slang, 'expense', corrected: true);
      // Khác số tiền và bỏ dấu vẫn là câu đó.
      final action = reply('bay 90k cho tam beo').action!;
      expect(action.kind, ScheduleActionKind.money);
      expect(action.money!.isIncome, isFalse);
      expect(action.money!.amount, 90000);
    });

    test('sửa được cả câu mà luật lệnh hiểu nhầm', () async {
      const text = 'Hủy vé máy bay mai 9h';
      expect(reply(text).action, isNull);
      expect(
        reply(text, correctIntent: 'add_task').action!.kind,
        ScheduleActionKind.add,
      );
    });

    test('thiếu chi tiết thì nói thiếu gì, không bịa', () {
      expect(reply('bay màu', correctIntent: 'expense').action, isNull);
      expect(
        reply('bay màu', correctIntent: 'expense').text,
        contains('chưa có số tiền'),
      );
      expect(reply('lùi kèo', correctIntent: 'move_task').action, isNull);
      expect(reply('ê', correctIntent: 'ask').action, isNull);
    });

    test('nơi đã từng ghi chi thì trợ lý nhận ra', () {
      ScheduleReply ask(List<ExpenseModel> history) => ScheduleChat.reply(
        'co ba 45k',
        const [],
        now: now,
        data: LifeData(tasks: const [], expenses: history, now: now),
        history: history,
      );
      expect(ask(const []).action, isNull);
      final money = ask([expense('Cô Ba', 'education')]).action!.money!;
      expect(money.amount, 45000);
      expect(money.categoryId, 'education');
    });

    test('xác nhận không ghi đè dấu đã sửa', () async {
      await PersonalMemory.learn(_intent, slang, 'expense', corrected: true);
      await PersonalMemory.learn(_intent, slang, 'expense', corrected: false);
      expect(PersonalMemory.correction(_intent, slang), 'expense');
      expect(PersonalMemory.lessons(_intent), hasLength(1));
    });

    test('mỗi tài khoản học riêng', () async {
      await PersonalMemory.learn(_intent, slang, 'expense', corrected: true);
      await LocalDb.switchUser('nguoi-khac');
      expect(PersonalMemory.lessons(_intent), isEmpty);
      expect(PersonalMemory.correction(_intent, slang), isNull);
    });
  });

  group('Lớp học riêng', () {
    final model = SentenceModel.instance!;
    String? before(String text) => model.intent(text).label;
    const things = ['đá banh', 'họp lớp', 'gặp khách', 'đón em', 'ăn cưới'];

    test('ít câu thì chưa học', () {
      final result = PersonalHead.train(model, _intent, const [
        (text: 'lùi kèo', label: 'move_task'),
      ], before: before);
      expect(result.head, isNull);
      expect(result.check, isNull);
    });

    test('học được cách nói riêng, kể cả câu chưa từng gặp', () {
      final samples = [
        for (var i = 0; i < 20; i++)
          i.isEven
              ? (text: 'bể kèo ${things[i % 5]} $i', label: 'cancel_task')
              : (text: 'ghim ${things[i % 5]} $i', label: 'add_task'),
      ];
      final result = PersonalHead.train(
        model,
        _intent,
        samples,
        before: before,
      );
      expect(result.check!.mine, greaterThan(result.check!.before));
      expect(result.head!.predict('bể kèo dọn nhà').label, 'cancel_task');
      expect(
        result.head!.predict('sáng nay cà phê 35k').label,
        model.intent('sáng nay cà phê 35k').label,
      );
    });

    test('mạng có sẵn đã đúng thì không thay', () {
      final samples = [
        for (var i = 0; i < 20; i++)
          (text: 'cà phê ${i + 20}k', label: before('cà phê ${i + 20}k')!),
      ];
      final result = PersonalHead.train(
        model,
        _intent,
        samples,
        before: before,
      );
      expect(result.check, isNotNull);
      expect(result.head, isNull);
    });
  });

  test('danh mục việc đã sửa thắng từ khóa có sẵn', () async {
    expect(TaskCategorizer.suggest('Báo cáo cô Lan'), 'work');
    await PersonalMemory.learn(
      PersonalMemory.taskHead,
      'Báo cáo cô Lan',
      'study',
      corrected: true,
    );
    expect(TaskCategorizer.suggest('bao cao co lan'), 'study');
  });

  test('quên khung giờ quen và thói quen trễ', () async {
    final tasks = [
      for (var i = 1; i <= 40; i++)
        TaskModel(
            id: '$i',
            title: i.isEven ? 'Học tiếng Anh' : 'Dọn nhà',
            createdAt: now.subtract(Duration(days: i, hours: 5)),
            dueDate: now.subtract(Duration(days: i)),
            categoryId: i.isEven ? 'study' : 'personal',
            isCompleted: true,
          )
          ..endAt = now.subtract(Duration(days: i, hours: -1))
          ..completedAt = now.subtract(
            Duration(days: i, hours: i.isEven ? -3 : 3),
          ),
    ];
    final late = LateRiskModel.train(tasks, now)!;
    expect(late.patterns.first, '20/20 việc nhóm Học tập bị trễ');
    expect(late.check.correct, late.check.tested);
    await PersonalMemory.forget(PersonalMemory.lateTopic, now: now);
    expect(LateRiskModel.train(tasks, now), isNull);

    Set<String> routines() => {
      for (final r in RoutineEngine.learn(tasks, now)) r.title,
    };
    expect(routines(), {'Học tiếng Anh', 'Dọn nhà'});
    await PersonalMemory.forget(
      PersonalMemory.routineTopic('dọn nhà'),
      now: now,
    );
    expect(routines(), {'Học tiếng Anh'});
  });

  testWidgets('chat: báo hiểu sai, chọn ý đúng, app nhớ', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeAssistantChat(tasks: const [], onChanged: () async {}),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Hủy vé máy bay mai 9h');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Không đúng ý?'));
    await tester.pumpAndSettle();
    await _tapAndSave(tester, find.widgetWithText(ActionChip, 'Thêm việc'));
    expect(find.text('Xác nhận'), findsOneWidget);
    expect(
      PersonalMemory.correction(_intent, 'Hủy vé máy bay mai 9h'),
      'add_task',
    );
  });

  testWidgets('chat: khoản tiền sai nhóm thì đổi được nhóm', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeAssistantChat(tasks: const [], onChanged: () async {}),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Trưa nay cà phê 35k');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ qua'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đổi nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Giải trí'));
    await tester.pumpAndSettle();
    expect(find.textContaining('nhóm Giải trí'), findsOneWidget);
    expect(find.text('Xác nhận'), findsOneWidget);
  });

  testWidgets('màn hình "App đã học gì về bạn" hiện và quên được', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await PersonalMemory.learn(
        _intent,
        'bay 35k cho Tám Béo',
        'expense',
        corrected: true,
      );
      for (var i = 0; i < 3; i++) {
        await ExpenseDb.add(
          amount: 50000,
          isIncome: false,
          categoryId: 'food',
          date: now,
          note: 'Highland',
        );
      }
    });
    await tester.pumpWidget(const MaterialApp(home: LearnedScreen()));
    expect(find.text('"bay 35k cho Tám Béo"'), findsOneWidget);
    expect(find.text('highland'), findsOneWidget);
    expect(find.textContaining('1/12 câu'), findsOneWidget);
    await _tapAndSave(tester, find.byTooltip('Quên').first);
    expect(find.text('"bay 35k cho Tám Béo"'), findsNothing);
    expect(ExpenseDb.getAll(), hasLength(3));
  });
}
