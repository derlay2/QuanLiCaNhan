// Hoàn tác trên máy Android thật: nhắc hạn, tệp đính kèm và các màn hình. Chạy:
//   flutter test integration_test/undo_device_test.dart -d emulator-5554
// Máy hỏi quyền thông báo ở lần đầu, phải bấm Cho phép thì test mới chạy tiếp.
// Dữ liệu nằm ở các tài khoản giả "ht_...", không gửi lên máy chủ. Nên chạy trên
// máy ảo chỉ đọc (-read-only) để không để lại gì.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_actions.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_feedback.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/screens/root_screen.dart';
import 'package:quan_ly_ca_nhan/services/habit_repository.dart';
import 'package:quan_ly_ca_nhan/services/notification_service.dart';
import 'package:quan_ly_ca_nhan/services/schedule_action_runner.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';

final _run = DateTime.now().millisecondsSinceEpoch;
var _user = 0;

Future<void> _newUser() async {
  _user++;
  await LocalDb.switchUser('ht_${_run}_$_user');
  await ExpenseDb.switchUser('ht_${_run}_$_user');
  await SuggestionFeedback.reset();
  await NotificationService.cancelAll();
}

Future<void> _settle(WidgetTester tester, [int ms = 700]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await _settle(tester, 150);
  await tester.tap(finder.first);
  await _settle(tester);
}

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(key: UniqueKey(), home: const RootScreen()),
  );
  await _settle(tester);
}

Future<TaskModel> _meeting({List<String> attachments = const []}) =>
    LocalDb.createTask(
      title: 'Họp nhóm',
      dueDate: DateTime.now().add(const Duration(days: 3)),
      attachments: attachments,
    );

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final undo = find.text('Hoàn tác');

  setUpAll(() async {
    await NotificationService.init();
    await LocalDb.init(userId: 'ht_$_run');
    await ExpenseDb.switchUser('ht_$_run');
    await SuggestionFeedback.init();
    await SentenceModel.load();
  });

  testWidgets('hủy việc rồi hoàn tác: nhắc hạn được đặt lại', (_) async {
    await _newUser();
    final task = await _meeting();
    final reminders = await NotificationService.pendingCount();
    expect(reminders, greaterThan(0));
    final result = await ScheduleActionRunner.run(
      ScheduleAction(
        kind: ScheduleActionKind.cancel,
        title: task.title,
        taskId: task.id,
      ),
    );
    expect(await NotificationService.pendingCount(), 0);
    await result.undo!.run();
    expect(await NotificationService.pendingCount(), reminders);
  });

  testWidgets('thêm việc rồi hoàn tác: không còn nhắc hạn', (_) async {
    await _newUser();
    final result = await ScheduleActionRunner.run(
      ScheduleAction(
        kind: ScheduleActionKind.add,
        title: 'Nộp bài',
        dueDate: DateTime.now().add(const Duration(days: 3)),
      ),
    );
    expect(await NotificationService.pendingCount(), greaterThan(0));
    await result.undo!.run();
    expect(await NotificationService.pendingCount(), 0);
  });

  testWidgets('gợi ý đổi giờ nhắc: trả lại giờ cũ', (_) async {
    await _newUser();
    final before = SettingsService.reminderMinutes;
    await _meeting();
    final reminders = await NotificationService.pendingCount();
    final back = await applySuggestionAction(const SetReminderAction(15));
    expect(SettingsService.reminderMinutes, 15);
    await back.run();
    expect(SettingsService.reminderMinutes, before);
    expect(await NotificationService.pendingCount(), reminders);
  });

  testWidgets('trang chính: xóa việc có tệp, hoàn tác thì tệp còn', (
    tester,
  ) async {
    await _newUser();
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/ht_$_run.txt')..writeAsStringSync('x');
    await _meeting(attachments: [file.path]);
    await _open(tester);
    await _tap(tester, find.byTooltip('Công việc của bạn'));

    await _tap(tester, find.byTooltip('Xóa công việc'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Xóa'));
    expect(LocalDb.getAllTasks(), isEmpty);
    await _tap(tester, undo);
    expect(LocalDb.getAllTasks().single.attachments, [file.path]);
    expect(file.existsSync(), isTrue);

    // Không hoàn tác thì tệp được dọn khi thông báo tắt.
    await _tap(tester, find.byTooltip('Xóa công việc'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Xóa'));
    // Đo bằng đồng hồ thật: mỗi lần pump trên máy ảo lâu hơn 50 ms.
    final shown = Stopwatch()..start();
    while (undo.evaluate().isNotEmpty && shown.elapsed.inSeconds < 15) {
      expect(file.existsSync(), isTrue);
      await tester.pump(const Duration(milliseconds: 50));
    }
    debugPrint('Nút hoàn tác hiện ${shown.elapsedMilliseconds} ms');
    expect(shown.elapsed.inSeconds, inInclusiveRange(6, 9));
    await _settle(tester);
    expect(file.existsSync(), isFalse);
  });

  testWidgets('trợ lý trang chính: hủy rồi hoàn tác', (tester) async {
    await _newUser();
    final task = await _meeting();
    await _open(tester);
    await _tap(tester, find.byTooltip('Trợ lý'));
    final field = find.widgetWithText(TextField, 'Hỏi hoặc ra lệnh cho trợ lý');
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Hủy họp nhóm');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await _settle(tester);
    await _tap(tester, find.text('Xác nhận'));
    expect(LocalDb.getAllTasks(), isEmpty);
    await _tap(tester, undo);
    expect(LocalDb.getAllTasks().single.id, task.id);
    expect(find.text('Đã hoàn tác.'), findsOneWidget);
  });

  testWidgets('bảng thói quen: nút hoàn tác nằm trong bảng', (tester) async {
    await _newUser();
    await HabitRepository.merge('7', 'Đọc sách', {'2026-12-25', '2026-12-26'});
    await _open(tester);
    await _tap(tester, find.byIcon(Icons.local_fire_department_rounded));
    await _tap(tester, find.byTooltip('Xóa thói quen'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Xóa'));
    expect(HabitRepository.habits.value, isEmpty);
    await _tap(tester, undo);
    expect(HabitRepository.habits.value.single.days, hasLength(2));
  });
}
