import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/habit_engine.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/late_risk.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_actions.dart';
import 'package:quan_ly_ca_nhan/ai/task_money.dart';
import 'package:quan_ly_ca_nhan/ai/today_overview.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/widgets/record_expense_sheet.dart';
import 'package:quan_ly_ca_nhan/widgets/today_card.dart';

import 'test_helpers.dart';

/// Liên kết giữa công việc, tiền và sức khỏe.
void main() {
  // Thứ Sáu 25/12/2026, 09:00.
  final now = DateTime(2026, 12, 25, 9);
  var id = 0;
  var user = 0;

  TaskModel task(String title, {DateTime? due, bool done = false}) => TaskModel(
    id: '${id++}',
    title: title,
    createdAt: DateTime(2026, 12),
    dueDate: due,
    isCompleted: done,
    completedAt: done ? due : null,
  );

  ExpenseModel spend(
    DateTime date,
    int amount,
    String note, {
    String category = 'bills',
    bool isIncome = false,
  }) => ExpenseModel(
    id: '${id++}',
    amount: amount,
    categoryId: category,
    date: date,
    createdAt: date,
    note: note,
    isIncome: isIncome,
  );

  List<ExpenseModel> power() => [
    spend(DateTime(2026, 9, 20), 450000, 'Tiền điện tháng 9'),
    spend(DateTime(2026, 10, 21), 470000, 'Tiền điện tháng 10'),
    spend(DateTime(2026, 11, 20), 520000, 'Tiền điện tháng 11'),
  ];

  setUpAll(() async {
    useMemoryKeyStore();
    final dir = Directory.systemTemp.createTempSync('life_links_');
    await LocalDb.init(path: dir.path);
  });
  setUp(() async {
    user++;
    await LocalDb.switchUser('u$user');
    await ExpenseDb.switchUser('u$user');
  });

  group('Xong việc thì hỏi ghi tiền', () {
    TaskExpense? suggest(
      String title, [
      List<ExpenseModel> history = const [],
    ]) => TaskMoney.suggest(task(title), history: history, now: now);

    test('tên việc ghi rõ số tiền', () {
      final offer = suggest('Đóng tiền điện 500k')!;
      expect(offer.amount, 500000);
      expect(offer.isIncome, isFalse);
      expect(offer.categoryId, 'bills');
      expect(offer.note, 'Đóng tiền điện');
      expect(offer.pastAmounts, isEmpty);
    });

    test('không ghi số tiền thì đoán từ các lần trước', () {
      for (final title in [
        'Đóng tiền điện',
        'dong tien dien',
        'Trả hóa đơn điện tháng 12',
      ]) {
        final offer = suggest(title, power())!;
        expect(offer.amount, 470000, reason: title);
        expect(offer.pastAmounts, [520000, 470000, 450000], reason: title);
        expect(offer.categoryId, 'bills', reason: title);
      }
    });

    test('việc không tốn tiền thì không hỏi', () {
      final history = [
        ...power(),
        for (final m in [9, 10, 11])
          spend(DateTime(2026, m, 5), 1500000, 'Học phí tiếng Anh'),
      ];
      for (final title in [
        'Họp nhóm',
        'Mua điện thoại',
        'Sửa điện',
        'Họp phòng 305',
        'Học tiếng Anh',
        'Hỏi giá laptop 15tr',
      ]) {
        expect(suggest(title, history), isNull, reason: title);
      }
      expect(suggest('Đóng tiền học phí tiếng Anh', history), isNotNull);
    });

    test('một lần thì chưa đủ để đoán', () {
      expect(suggest('Đóng tiền điện', [power().last]), isNull);
    });

    test('đã ghi cho kỳ này thì không hỏi lại', () {
      final paid = [
        ...power(),
        spend(DateTime(2026, 12, 18), 480000, 'Tiền điện'),
      ];
      expect(suggest('Đóng tiền điện', paid), isNull);
      // Đúng khoản đó vừa ghi tay hôm nay.
      expect(
        suggest('Đóng tiền điện 500k', [spend(now, 500000, 'Tiền điện')]),
        isNull,
      );
    });

    test('khoản thu cũng hỏi', () {
      final salary = [
        for (final m in [10, 11])
          spend(
            DateTime(2026, m, 25),
            12000000,
            'Lương',
            category: 'salary',
            isIncome: true,
          ),
      ];
      final offer = suggest('Nhận lương', salary)!;
      expect(offer.isIncome, isTrue);
      expect(offer.amount, 12000000);
    });

    test('bỏ qua ba lần thì thôi hỏi, ghi một lần thì đếm lại', () async {
      await TaskMoney.answered('Đóng tiền điện tháng 10', recorded: false);
      await TaskMoney.answered('Đóng tiền điện tháng 11', recorded: false);
      expect(suggest('Đóng tiền điện', power()), isNotNull);
      await TaskMoney.answered('Trả tiền điện', recorded: false);
      expect(suggest('Đóng tiền điện', power()), isNull);
      expect(TaskMoney.silenced().single.text, 'điện');
      // Việc khác vẫn hỏi.
      expect(suggest('Đóng tiền mạng 200k', power()), isNotNull);

      await TaskMoney.answered('Đóng tiền điện', recorded: true);
      expect(suggest('Đóng tiền điện', power()), isNotNull);
      expect(TaskMoney.silenced(), isEmpty);
    });
  });

  test('đọc số tiền hàng tỷ và số viết làm hai phần', () {
    for (final (text, amount, note) in [
      ('Mua nhà 2 tỷ', 2000000000, 'Mua nhà'),
      ('bán đất 3,5 tỉ', 3500000000, 'Bán đất'),
      ('mua đất 1 tỷ 2', 1200000000, 'Mua đất'),
      ('mua nhà 2 tỷ 500 triệu', 2500000000, 'Mua nhà'),
      ('mua xe 1tr 200k', 1200000, 'Mua xe'),
      ('trả nợ 1tr 200k', 1200000, 'Trả nợ'),
      ('góp vốn công ty 5tr', 5000000, 'Góp vốn công ty'),
      ('đặt cọc 1tr còn 2tr', 1000000, 'Đặt cọc còn 2tr'),
      ('áo 200k 150k', 200000, 'Áo 150k'),
    ]) {
      final parsed = ExpenseTextParser.parse(text, now: now);
      expect(parsed.amount, amount, reason: text);
      expect(parsed.note, note, reason: text);
    }
  });

  group('Nhắc khoản trả hằng tháng', () {
    Suggestion? reminder(
      List<ExpenseModel> expenses, {
      List<TaskModel> tasks = const [],
      DateTime? at,
    }) => HabitEngine.financeSuggestions(
      HabitInput(now: at ?? now, expenses: expenses, tasks: tasks),
    ).where((s) => s.type == SuggestionType.billReminder).firstOrNull;

    test('ba tháng liền thì đề nghị tạo việc lặp', () {
      final action = reminder(power())!.action as AddBillTaskAction;
      expect(action.title, 'Đóng tiền điện');
      // Ngày 20 tháng này đã qua mà chưa ghi: nhắc từ tháng sau.
      expect(action.dueDate, DateTime(2027, 1, 20, 9));
      final early =
          reminder(power(), at: DateTime(2026, 12, 10))!.action
              as AddBillTaskAction;
      expect(early.dueDate, DateTime(2026, 12, 20, 9));
    });

    test('đã có việc đó, hoặc mua nhiều lần mỗi tháng thì thôi', () {
      expect(reminder(power(), tasks: [task('Trả tiền điện')]), isNull);
      expect(
        reminder([
          for (final m in [9, 10, 11])
            for (final d in [3, 10, 17])
              spend(DateTime(2026, m, d), 60000, 'Xăng'),
        ]),
        isNull,
      );
      expect(reminder(power().skip(1).toList()), isNull);
    });

    test('ngày 31 không tràn sang tháng sau', () {
      final action =
          reminder([
                for (final (m, d) in [(12, 31), (1, 31)])
                  spend(
                    DateTime(m == 12 ? 2026 : 2027, m, d),
                    90000,
                    'Netflix',
                  ),
                spend(DateTime(2026, 11, 30), 90000, 'Netflix'),
              ], at: DateTime(2027, 2, 10))!.action
              as AddBillTaskAction;
      expect(action.title, 'Trả Netflix');
      expect(action.dueDate, DateTime(2027, 2, 28, 9));
    });

    test('bấm áp dụng thì có việc lặp hằng tháng, và khép kín vòng', () async {
      await applySuggestionAction(reminder(power())!.action!);
      final created = LocalDb.getAllTasks().single;
      expect(created.title, 'Đóng tiền điện');
      expect(created.recurrenceType, TaskRecurrence.monthly.index);
      expect(reminder(power(), tasks: [created]), isNull);
      expect(
        TaskMoney.suggest(created, history: power(), now: now)?.amount,
        470000,
      );
    });
  });

  group('Thẻ "Hôm nay"', () {
    const profile = HealthProfile(
      age: 25,
      heightCm: 170,
      weightKg: 65,
      gender: HealthGender.undisclosed,
      daysPerWeek: 3,
      sessionMinutes: 30,
      goal: FitnessGoal.general,
      level: FitnessLevel.beginner,
    );

    TodayOverview of({
      List<TaskModel> tasks = const [],
      List<ExpenseModel> expenses = const [],
      int budget = 0,
      HealthProfile? health,
      LateRiskModel? model,
      DateTime? at,
    }) => TodayOverview.of(
      LifeData(
        tasks: tasks,
        expenses: expenses,
        monthlyBudget: budget,
        profile: health,
        now: at ?? now,
      ),
      lateModel: model,
    );

    test('tiền còn nên chi: chia đều phần còn lại, trừ phần đã chi', () {
      // Còn 7 ngày. Đã chi 2.400.000 trước hôm nay, ngân sách 3.100.000.
      final expenses = [
        for (var d = 1; d <= 24; d++)
          spend(DateTime(2026, 12, d), 100000, 'Ăn', category: 'food'),
      ];
      expect(of(expenses: expenses, budget: 3100000).canSpend, 100000);
      final eaten = [...expenses, spend(now, 30000, 'Ăn', category: 'food')];
      expect(of(expenses: eaten, budget: 3100000).canSpend, 70000);
      expect(of(expenses: eaten, budget: 3100000).spentToday, 30000);
      final over = [...expenses, spend(now, 150000, 'Ăn', category: 'food')];
      expect(of(expenses: over, budget: 3100000).canSpend, -50000);
      expect(of(expenses: eaten).canSpend, isNull);
    });

    test('người mới, chưa có lịch sử, vẫn trừ phần đã chi hôm nay', () {
      for (final (spent, left) in [(40000, 60000), (170000, -70000)]) {
        final result = of(
          expenses: [spend(now, spent, 'Ăn', category: 'food')],
          budget: 700000,
        );
        expect(result.canSpend, left);
      }
    });

    test('chừa khoản cố định chưa trả, và trả rồi thì không trừ hai lần', () {
      final rent = [
        for (final m in [9, 10, 11])
          spend(DateTime(2026, m, 25), 3000000, 'Tiền trọ'),
      ];
      final before = of(expenses: rent, budget: 3700000);
      expect(before.canSpend, 100000);
      expect(before.reserved, 3000000);
      final paid = of(
        expenses: [...rent, spend(now, 3000000, 'Tiền trọ')],
        budget: 3700000,
      );
      expect(paid.canSpend, 100000);
      expect(paid.reserved, 0);
      expect(paid.spentToday, 3000000);
    });

    test('buổi tập: đã xếp giờ, theo lộ trình, hoặc chưa có hồ sơ', () {
      final workout = task(
        'Tập luyện: Đi bộ nhanh',
        due: DateTime(2026, 12, 25, 18),
      );
      expect(of(tasks: [workout]).workout, workout);
      expect(of().hasHealthProfile, isFalse);
      final days = [
        for (var d = 21; d <= 27; d++)
          of(health: profile, at: DateTime(2026, 12, d, 9)).plannedActivity,
      ];
      expect(days.whereType<String>(), hasLength(3));
    });

    test('việc dễ trễ nhất lấy từ mô hình đã học', () {
      final history = [
        for (var i = 0; i < 40; i++)
          TaskModel(
            id: 'h$i',
            title: 'Việc $i',
            createdAt: DateTime(2026, 9).add(Duration(days: i * 2 - 3)),
            dueDate: DateTime(2026, 9, 1, 15).add(Duration(days: i * 2)),
            categoryId: i.isEven ? 'study' : 'work',
            isCompleted: true,
            completedAt: DateTime(
              2026,
              9,
              1,
              i.isEven ? 20 : 10,
            ).add(Duration(days: i * 2)),
          ),
      ];
      final study = task('Nộp báo cáo', due: DateTime(2026, 12, 26, 15))
        ..categoryId = 'study';
      final work = task('Gọi khách', due: DateTime(2026, 12, 26, 15));
      final tasks = [...history, study, work];
      final model = LateRiskModel.train(tasks, now);
      final (risky, risk) = of(tasks: tasks, model: model).risky!;
      expect(risky.title, 'Nộp báo cáo');
      expect(risk.reason, contains('Học tập'));
      expect(of(tasks: tasks).risky, isNull);
    });

    testWidgets('hiện đủ ba phần và bấm vào thì mở đúng phần', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TodayCard(
                overview: of(
                  tasks: [
                    task('Họp nhóm', due: DateTime(2026, 12, 25, 15)),
                    task(
                      'Tập luyện: Đi bộ nhanh',
                      due: DateTime(2026, 12, 25, 18),
                    ),
                  ],
                  budget: 700000,
                ),
                onOpenTasks: () => opened.add('việc'),
                onOpenFinance: () => opened.add('tiền'),
                onOpenHealth: () => opened.add('sức khỏe'),
                onOpenTask: (task) => opened.add(task.title),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hôm nay: 0/2 việc'));
      await tester.tap(find.text('Hôm nay còn nên chi 100.000 đ'));
      await tester.tap(find.text('Tập lúc 18:00: Đi bộ nhanh'));
      expect(opened, ['việc', 'tiền', 'Tập luyện: Đi bộ nhanh']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chữ to và màn hình hẹp không bị tràn', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: TodayCard(
                  overview: of(),
                  onOpenTasks: () {},
                  onOpenFinance: () {},
                  onOpenHealth: () {},
                  onOpenTask: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Chưa có lộ trình vận động'), findsOneWidget);
    });
  });

  group('Bảng hỏi ghi tiền', () {
    Future<Future<({ParsedExpense? money, bool declined})>> open(
      WidgetTester tester,
    ) async {
      late Future<({ParsedExpense? money, bool declined})> answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => answer = showRecordExpenseSheet(
                context,
                const TaskExpense(
                  note: 'Đóng tiền điện',
                  amount: 470000,
                  isIncome: false,
                  categoryId: 'bills',
                  pastAmounts: [520000, 470000, 450000],
                ),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('cho thấy căn cứ, sửa số tiền rồi ghi', (tester) async {
      final answer = await open(tester);
      expect(find.textContaining('520k, 470k, 450k'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '495000');
      await tester.pump();
      await tester.tap(find.text('Ghi chi'));
      await tester.pumpAndSettle();
      final result = await answer;
      expect(result.money!.amount, 495000);
      expect(result.money!.categoryId, 'bills');
      expect(result.declined, isFalse);
    });

    testWidgets('không ghi khác với chỉ đóng bảng', (tester) async {
      var answer = await open(tester);
      await tester.tap(find.text('Không ghi'));
      await tester.pumpAndSettle();
      expect(await answer, (money: null, declined: true));

      answer = await open(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(await answer, (money: null, declined: false));
    });

    testWidgets('số tiền trống thì không ghi được', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Ghi chi'))
            .onPressed,
        isNull,
      );
    });
  });
}
