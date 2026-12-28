import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/personal_memory.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_actions.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_feedback.dart';
import 'package:quan_ly_ca_nhan/ai/task_assistant.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/screens/add_task_screen.dart';
import 'package:quan_ly_ca_nhan/screens/finance_screen.dart';
import 'package:quan_ly_ca_nhan/screens/health_plan_screen.dart';
import 'package:quan_ly_ca_nhan/screens/home_screen.dart';
import 'package:quan_ly_ca_nhan/screens/learned_screen.dart';
import 'package:quan_ly_ca_nhan/services/habit_repository.dart';
import 'package:quan_ly_ca_nhan/services/schedule_action_runner.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';
import 'package:quan_ly_ca_nhan/services/undo.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/widgets/deadline_import_sheet.dart';
import 'package:quan_ly_ca_nhan/widgets/habit_tracker_card.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_assistant_chat.dart';
import 'package:quan_ly_ca_nhan/widgets/home/week_calendar.dart';
import 'package:quan_ly_ca_nhan/widgets/suggestion_panel.dart';

import 'test_helpers.dart';

/// Mọi thứ người dùng thấy được của một việc, để so trước và sau hoàn tác.
List<Object?> _look(TaskModel t) => [
  t.id,
  t.title,
  t.dueDate,
  t.endAt,
  t.isCompleted,
  t.categoryId,
  t.priorityLevel,
  t.recurrenceType,
  t.note,
  t.useAlarm,
  for (final s in t.subtasks) '${s.title}:${s.isDone}',
  ...t.attachments,
];

List<Object?> _money(ExpenseModel e) => [
  e.id,
  e.amount,
  e.isIncome,
  e.categoryId,
  e.date,
  e.note,
];

List<Object?> get _allTasks => [
  for (final t in LocalDb.getAllTasks()) _look(t),
];

const _profile = HealthProfile(
  heightCm: 170,
  weightKg: 65.5,
  age: 22,
  gender: HealthGender.undisclosed,
  goal: FitnessGoal.general,
  level: FitnessLevel.regular,
  daysPerWeek: 4,
  sessionMinutes: 45,
  equipment: ExerciseEquipment.gym,
  movementLimit: MovementLimit.none,
);

Suggestion _suggest(SuggestionAction? action) => Suggestion(
  id: 'thu',
  type: SuggestionType.budgetForecast,
  title: 'Gợi ý thử',
  message: 'Nội dung',
  icon: Icons.abc,
  color: Colors.teal,
  weight: 1,
  action: action,
);

void main() {
  var user = 0;

  setUpAll(() async {
    useMemoryKeyStore();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (_) async => 1,
        );
    final dir = Directory.systemTemp.createTempSync('undo_');
    await LocalDb.init(path: dir.path);
  });
  setUp(() async {
    user++;
    await LocalDb.switchUser('undo$user');
    await ExpenseDb.switchUser('undo$user');
    await SuggestionFeedback.reset();
  });

  Future<TaskModel> meeting() => LocalDb.createTask(
    title: 'Họp nhóm',
    dueDate: DateTime(2030, 1, 7, 15),
    endAt: DateTime(2030, 1, 7, 16, 30),
    categoryId: 'study',
    priorityLevel: 2,
    recurrenceType: TaskRecurrence.weekly.index,
    note: 'Phòng B203',
    subtasks: [SubTask(title: 'In tài liệu', isDone: true)],
  );

  group('dữ liệu trở lại như cũ', () {
    Future<Undo> act(ScheduleAction action) async =>
        (await ScheduleActionRunner.run(action)).undo!;

    test('trợ lý hủy việc', () async {
      final task = await meeting();
      final before = _allTasks;
      final undo = await act(
        ScheduleAction(
          kind: ScheduleActionKind.cancel,
          title: task.title,
          taskId: task.id,
        ),
      );
      expect(LocalDb.getAllTasks(), isEmpty);
      expect(await undo.run(), isTrue);
      expect(_allTasks, before);
    });

    test('trợ lý dời việc, giữ phần người dùng vừa sửa', () async {
      final task = await meeting();
      final undo = await act(
        ScheduleAction(
          kind: ScheduleActionKind.move,
          title: task.title,
          taskId: task.id,
          dueDate: DateTime(2030, 1, 9, 8),
        ),
      );
      expect(LocalDb.getTask(task.id)!.endAt, DateTime(2030, 1, 9, 9, 30));
      await LocalDb.updateTask(id: task.id, title: 'Họp nhóm đồ án');
      await undo.run();
      final back = LocalDb.getTask(task.id)!;
      expect(back.dueDate, DateTime(2030, 1, 7, 15));
      expect(back.endAt, DateTime(2030, 1, 7, 16, 30));
      expect(back.title, 'Họp nhóm đồ án');
    });

    test('dời việc chưa có hạn thì trở lại không có hạn', () async {
      final task = await LocalDb.createTask(title: 'Mua sách');
      final undo = await act(
        ScheduleAction(
          kind: ScheduleActionKind.move,
          title: task.title,
          taskId: task.id,
          dueDate: DateTime(2030, 1, 9, 8),
          endAt: DateTime(2030, 1, 9, 9),
        ),
      );
      await undo.run();
      expect(LocalDb.getTask(task.id)!.dueDate, isNull);
      expect(LocalDb.getTask(task.id)!.endAt, isNull);
    });

    test('trợ lý thêm nhiều việc, chỉ bỏ các việc vừa thêm', () async {
      await meeting();
      final before = _allTasks;
      final days = [DateTime(2030, 1, 8, 6), DateTime(2030, 1, 10, 6)];
      final undo = await act(
        ScheduleAction(
          kind: ScheduleActionKind.add,
          title: 'Tập gym',
          dueDate: days.first,
          dueDates: days,
        ),
      );
      expect(LocalDb.getAllTasks(), hasLength(3));
      await undo.run();
      expect(_allTasks, before);
    });

    test('trợ lý ghi tiền', () async {
      final undo = await act(
        const ScheduleAction(
          kind: ScheduleActionKind.money,
          title: 'Cà phê',
          money: ParsedExpense(note: 'Cà phê', amount: 35000),
        ),
      );
      expect(ExpenseDb.getAll(), hasLength(1));
      await undo.run();
      expect(ExpenseDb.getAll(), isEmpty);
    });

    test('việc đã mất từ trước thì không mời hoàn tác', () async {
      final result = await ScheduleActionRunner.run(
        const ScheduleAction(
          kind: ScheduleActionKind.cancel,
          title: 'Không có',
          taskId: 'khong-co',
        ),
      );
      expect(result.undo, isNull);
    });

    test('chỉ chạy một lần', () async {
      final task = await LocalDb.createTask(title: 'A');
      final undo = Undo.deletedTask(task.copy());
      await LocalDb.deleteTask(task.id);
      expect(await undo.run(), isTrue);
      await LocalDb.deleteTask(task.id);
      expect(await undo.run(), isFalse);
      expect(LocalDb.getAllTasks(), isEmpty);
    });

    // Gợi ý đổi giờ nhắc cần bộ nhắc hạn của Android, thử ở integration_test.
    test('các loại gợi ý', () async {
      final task = await meeting();
      await SettingsService.setMonthlyBudget(4000000);
      final before = _allTasks;
      for (final action in [
        const SetBudgetAction(5000000),
        const AddExpenseAction(
          amount: 100000,
          categoryId: 'food',
          note: 'Ăn trưa',
          isIncome: false,
        ),
        AddBillTaskAction(
          title: 'Đóng tiền trọ',
          dueDate: DateTime(2030, 2, 5, 9),
        ),
        SetRecurrenceAction(
          taskId: task.id,
          recurrence: TaskRecurrence.daily.index,
        ),
        RaisePriorityAction([task.id, 'khong-co']),
      ]) {
        final undo = await applySuggestionAction(action);
        await undo.run();
        expect(_allTasks, before, reason: '${action.runtimeType}');
        expect(SettingsService.monthlyBudget, 4000000);
        expect(ExpenseDb.getAll(), isEmpty);
      }
    });

    test('nâng mức ưu tiên thì trả đúng mức cũ của từng việc', () async {
      final low = await LocalDb.createTask(title: 'Thấp', priorityLevel: 0);
      final mid = await LocalDb.createTask(title: 'Vừa', priorityLevel: 1);
      final undo = await applySuggestionAction(
        RaisePriorityAction([low.id, mid.id]),
      );
      expect(LocalDb.getTask(low.id)!.priorityLevel, 2);
      await undo.run();
      expect(LocalDb.getTask(low.id)!.priorityLevel, 0);
      expect(LocalDb.getTask(mid.id)!.priorityLevel, 1);
    });

    test('phản hồi gợi ý: gợi ý hiện lại, số đếm như cũ', () async {
      final s = _suggest(null);
      final before = await SuggestionFeedback.snapshot(s);
      await SuggestionFeedback.dismiss(s);
      expect(SuggestionFeedback.visible([s]), isEmpty);
      await SuggestionFeedback.restore(before);
      expect(SuggestionFeedback.visible([s]), hasLength(1));
      expect(SuggestionFeedback.score(s.type), 0.5);
    });
  });

  test('đổi tài khoản giữa chừng thì không ghi sang người khác', () async {
    final task = await meeting();
    var extra = false;
    final undo = Undo.deletedTask(task.copy()).and(() async => extra = true);
    await LocalDb.deleteTask(task.id);
    await LocalDb.switchUser('nguoi-khac$user');
    expect(await undo.run(), isFalse);
    expect(extra, isFalse);
    expect(LocalDb.getAllTasks(), isEmpty);
  });

  group('hỏi việc của một ngày không ghi năm', () {
    final now = DateTime(2026, 12, 26, 9);
    TaskModel task(String title, DateTime due) =>
        TaskModel(id: title, title: title, createdAt: now, dueDate: due);
    final tasks = [
      task('Thi Toán', DateTime(2027, 1, 5, 7, 30)),
      task('Nộp báo cáo', DateTime(2026, 12, 20, 17)),
    ];

    test('5/1 vào cuối tháng 12 là năm sau', () {
      for (final question in ['5/1 có việc gì?', 'Ngày 5 tháng 1 có gì?']) {
        final answer = TaskAssistant.answerDirectly(question, tasks, now: now);
        expect(answer, startsWith('Thứ Ba 5/1 có 1 việc'), reason: question);
        expect(answer, contains('Thi Toán'));
      }
      expect(
        ScheduleChat.reply('5/1 có việc gì?', tasks, now: now).text,
        contains('Thi Toán'),
      );
    });

    test('ngày vừa qua và ngày trong năm vẫn như trước', () {
      expect(
        TaskAssistant.answerDirectly('20/12 có việc gì?', tasks, now: now),
        contains('Nộp báo cáo'),
      );
      expect(
        TaskAssistant.answerDirectly(
          '5/1 có việc gì?',
          tasks,
          now: DateTime(2027, 1, 10, 9),
        ),
        contains('Thi Toán'),
      );
    });
  });

  group('bấm nút Hoàn tác trên màn hình', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> press(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(() => tester.tap(finder));
      await settle(tester);
    }

    Future<void> show(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: home));
      await settle(tester);
    }

    /// Đóng màn hình; lần ghi Hive cuối phải ở đồng hồ thật (xem
    /// home_money_flow_test.dart).
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      await tester.runAsync(() async {
        unawaited(PersonalMemory.doneAskingMoney(''));
        unawaited(HabitRepository.remove('0'));
        unawaited(SettingsService.setMonthlyBudget(0));
        unawaited(LocalDb.deleteTask(''));
        unawaited(ExpenseDb.delete(''));
      });
      await settle(tester);
    }

    final undoButton = find.text('Hoàn tác');

    testWidgets('chat: hủy việc rồi lấy lại, quên luôn điều vừa học', (
      tester,
    ) async {
      await tester.runAsync(meeting);
      final before = _allTasks;
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: HomeAssistantChat(
              tasks: LocalDb.getAllTasks(),
              onChanged: () async {},
            ),
          ),
        ),
      );
      Future<void> say(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await settle(tester);
      }

      await say('Hủy họp nhóm');
      await press(tester, find.text('Xác nhận'));
      expect(LocalDb.getAllTasks(), isEmpty);
      final learned = PersonalMemory.lessons(PersonalMemory.intentHead).length;

      await press(tester, undoButton);
      expect(_allTasks, before);
      expect(find.text('Đã hoàn tác.'), findsOneWidget);
      expect(undoButton, findsNothing);
      expect(
        PersonalMemory.lessons(PersonalMemory.intentHead),
        isEmpty,
        reason: 'trước đó có $learned',
      );

      // Gửi câu mới thì nút của câu cũ biến mất.
      await say('Hủy họp nhóm');
      await press(tester, find.text('Xác nhận').last);
      expect(undoButton, findsOneWidget);
      await say('Tuần này có gì?');
      expect(undoButton, findsNothing);
      await close(tester);
    });

    testWidgets('thói quen: chuỗi ngày còn nguyên', (tester) async {
      await tester.runAsync(
        () => HabitRepository.merge('7', 'Đọc sách', {
          '2026-12-25',
          '2026-12-26',
        }),
      );
      await show(
        tester,
        const Scaffold(body: SingleChildScrollView(child: HabitTrackerCard())),
      );
      await press(tester, find.byTooltip('Xóa thói quen'));
      await press(tester, find.widgetWithText(FilledButton, 'Xóa'));
      expect(HabitRepository.habits.value, isEmpty);
      await press(tester, undoButton);
      final habit = HabitRepository.habits.value.single;
      expect(habit.name, 'Đọc sách');
      expect(habit.days, {'2026-12-25', '2026-12-26'});
      expect(undoButton, findsNothing);
      await close(tester);
    });

    testWidgets('việc con: về đúng chỗ cũ, còn dấu đã xong', (tester) async {
      final task = (await tester.runAsync(
        () => LocalDb.createTask(
          title: 'Làm đồ án',
          subtasks: [
            SubTask(title: 'Một'),
            SubTask(title: 'Hai', isDone: true),
            SubTask(title: 'Ba'),
          ],
        ),
      ))!;
      await show(tester, AddTaskScreen(task: task));
      await tester.scrollUntilVisible(
        find.text('Hai'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await press(tester, find.byTooltip('Xóa việc con').at(1));
      expect(find.text('Hai'), findsNothing);
      await press(tester, undoButton);
      final rows = tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .map((t) => ((t.title! as Text).data, t.value));
      expect(
        rows,
        containsAllInOrder([('Một', false), ('Hai', true), ('Ba', false)]),
      );
      await close(tester);
    });

    testWidgets('hồ sơ sức khỏe: đủ mọi ô', (tester) async {
      await tester.runAsync(() => SettingsService.saveHealthProfile(_profile));
      await show(tester, const HealthPlanScreen());
      await press(tester, find.byTooltip('Xóa hồ sơ sức khỏe'));
      expect(SettingsService.healthProfile, isNull);
      await press(tester, undoButton);
      final back = SettingsService.healthProfile!;
      expect(
        [back.heightCm, back.weightKg, back.age, back.daysPerWeek],
        [170, 65.5, 22, 4],
      );
      expect(back.sessionMinutes, 45);
      expect(back.level, FitnessLevel.regular);
      expect(back.equipment, ExerciseEquipment.gym);
      expect(find.text('65.5'), findsOneWidget);
      expect(find.byTooltip('Xóa hồ sơ sức khỏe'), findsOneWidget);
      await close(tester);
    });

    testWidgets('lịch tập: bỏ các buổi vừa thêm', (tester) async {
      await tester.runAsync(() => SettingsService.saveHealthProfile(_profile));
      await show(tester, const HealthPlanScreen());
      await press(tester, find.text('Có, xem lịch'));
      await press(tester, find.textContaining(RegExp(r'^Thêm \d+ buổi tập$')));
      expect(LocalDb.getAllTasks(), isNotEmpty);
      await press(tester, undoButton);
      expect(LocalDb.getAllTasks(), isEmpty);
      await close(tester);
    });

    testWidgets('điều app đã học: nhớ lại đúng như trước', (tester) async {
      await tester.runAsync(
        () => PersonalMemory.learn(
          PersonalMemory.intentHead,
          'bay 35k cho Tám Béo',
          'expense',
          corrected: true,
          now: DateTime(2026, 12, 1),
        ),
      );
      await show(tester, const LearnedScreen());
      await press(tester, find.byTooltip('Quên'));
      expect(PersonalMemory.lessons(PersonalMemory.intentHead), isEmpty);
      await press(tester, undoButton);
      final lesson = PersonalMemory.lessons(PersonalMemory.intentHead).single;
      expect(lesson.label, 'expense');
      expect(lesson.corrected, isTrue);
      expect(lesson.at, DateTime(2026, 12, 1));
      expect(find.textContaining('Tám Béo'), findsOneWidget);
      await close(tester);
    });

    testWidgets('gợi ý: bỏ qua nhầm thì hiện lại', (tester) async {
      await show(
        tester,
        Scaffold(
          body: SuggestionPanel(
            suggestions: [_suggest(const SetBudgetAction(5000000))],
          ),
        ),
      );
      await press(tester, find.text('Bỏ qua'));
      expect(find.text('Gợi ý thử'), findsNothing);
      await press(tester, undoButton);
      expect(find.text('Gợi ý thử'), findsOneWidget);

      await press(tester, find.text('Áp dụng'));
      expect(SettingsService.monthlyBudget, 5000000);
      await press(tester, undoButton);
      expect(SettingsService.monthlyBudget, 0);
      expect(find.text('Gợi ý thử'), findsOneWidget);
      await close(tester);
    });

    testWidgets('nhập nhiều việc từ văn bản', (tester) async {
      var reloads = 0;
      await show(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDeadlineImportSheet(
                context,
                onChanged: () async => reloads++,
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      );
      await press(tester, find.text('Mở'));
      await tester.enterText(
        find.byType(TextField),
        'Nộp báo cáo 17h ngày 7/1/2030\nHọp khoa 8h ngày 8/1/2030',
      );
      await settle(tester);
      await press(tester, find.text('Thêm 2 công việc'));
      expect(LocalDb.getAllTasks(), hasLength(2));
      await press(tester, undoButton);
      expect(LocalDb.getAllTasks(), isEmpty);
      expect(reloads, 2);
      await close(tester);
    });

    testWidgets('khoản chi: xóa trong màn sửa rồi lấy lại', (tester) async {
      await tester.runAsync(
        () => ExpenseDb.add(
          amount: 45000,
          isIncome: false,
          categoryId: 'food',
          date: DateTime.now(),
          note: 'Bún bò',
        ),
      );
      final before = _money(ExpenseDb.getAll().single);
      await show(tester, const FinanceScreen());
      await press(tester, find.text('Bún bò'));
      await press(tester, find.byTooltip('Xóa'));
      await press(tester, find.widgetWithText(FilledButton, 'Xóa'));
      expect(ExpenseDb.getAll(), isEmpty);
      expect(find.byType(FinanceScreen), findsOneWidget);
      await press(tester, undoButton);
      expect(_money(ExpenseDb.getAll().single), before);
      expect(find.text('Bún bò'), findsOneWidget);
      await close(tester);
    });

    testWidgets('ghi nhanh vượt ngân sách vẫn hoàn tác được', (tester) async {
      await tester.runAsync(() => SettingsService.setMonthlyBudget(100000));
      await show(tester, const FinanceScreen());
      await tester.enterText(find.byType(TextField).first, 'ăn tối 150k');
      await tester.pump();
      await press(tester, find.byIcon(Icons.send_rounded));
      expect(find.textContaining('vượt ngân sách'), findsOneWidget);
      expect(ExpenseDb.getAll(), hasLength(1));
      await press(tester, undoButton);
      expect(ExpenseDb.getAll(), isEmpty);
      await close(tester);
    });

    testWidgets('lịch tuần: kéo nhầm giờ, chép nhầm ngày', (tester) async {
      final task = (await tester.runAsync(meeting))!;
      final before = _allTasks;
      await show(tester, const HomeScreen());
      await press(tester, find.text('Lịch tháng'));
      await press(tester, find.text('Tuần'));
      WeekCalendar calendar() => tester.widget(find.byType(WeekCalendar));

      await tester.runAsync(() async {
        calendar().onTaskTimeChanged!(task, DateTime(2030, 1, 7, 20));
      });
      await settle(tester);
      expect(LocalDb.getTask(task.id)!.dueDate, DateTime(2030, 1, 7, 20));
      await press(tester, undoButton);
      expect(_allTasks, before);

      await tester.runAsync(() async {
        calendar().onTaskCopied!(task, DateTime(2030, 1, 8), 9);
      });
      await settle(tester);
      expect(LocalDb.getAllTasks(), hasLength(2));
      await press(tester, undoButton);
      expect(_allTasks, before);
      await close(tester);
    });

    testWidgets('nút còn đó sau 6 giây, hết sau 10 giây', (tester) async {
      await show(
        tester,
        Scaffold(
          body: SuggestionPanel(
            suggestions: [_suggest(const SetBudgetAction(5000000))],
          ),
        ),
      );
      await tester.runAsync(() => tester.tap(find.text('Bỏ qua')));
      await settle(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(undoButton, findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      expect(undoButton, findsNothing);
      await close(tester);
    });
  });
}
