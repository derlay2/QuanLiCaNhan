// Tìm việc bằng trợ lý và thao tác dưới ô lịch, trên máy Android thật. Chạy:
//   flutter test integration_test/search_device_test.dart -d emulator-5554
// Máy hỏi quyền thông báo ở lần đầu, phải bấm Cho phép thì test mới chạy tiếp.
// Dữ liệu nằm ở tài khoản giả "tk_...", không gửi lên máy chủ. Nên chạy trên máy
// ảo chỉ đọc (-read-only) để không để lại gì.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_feedback.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/screens/add_task_screen.dart';
import 'package:quan_ly_ca_nhan/screens/root_screen.dart';
import 'package:quan_ly_ca_nhan/services/notification_service.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_widgets.dart';

final _run = DateTime.now().millisecondsSinceEpoch;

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

/// Dừng lại vài giây để máy tính chụp màn hình.
Future<void> _shot(WidgetTester tester, String name) async {
  debugPrint('CHUP $name');
  final end = DateTime.now().add(const Duration(seconds: 4));
  while (DateTime.now().isBefore(end)) {
    await _settle(tester, 200);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await NotificationService.init();
    await LocalDb.init(userId: 'tk_$_run');
    await ExpenseDb.switchUser('tk_$_run');
    await SuggestionFeedback.init();
    await SentenceModel.load();
    final now = DateTime.now();
    DateTime at(int hour, [int days = 0]) =>
        DateTime(now.year, now.month, now.day + days, hour);
    await LocalDb.createTask(title: 'Gặp giảng viên', dueDate: at(15));
    await LocalDb.createTask(title: 'Đóng tiền điện', dueDate: at(21));
    await LocalDb.createTask(title: 'Họp nhóm', dueDate: at(9, 1));
    await LocalDb.createTask(
      title: 'Nộp báo cáo thực tập',
      dueDate: at(21, 2),
      note: 'Xin chữ ký giảng viên trước',
      subtasks: [
        SubTask(title: 'Vẽ biểu đồ', isDone: true),
        SubTask(title: 'Đọc soát chính tả'),
      ],
    );
  });

  testWidgets('trợ lý tìm nội dung con, theo buổi và theo giờ', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RootScreen()));
    await _settle(tester);
    await _tap(tester, find.byTooltip('Trợ lý').hitTestable());
    Future<void> ask(String question, String answer) async {
      final field = find.widgetWithText(
        TextField,
        'Hỏi hoặc ra lệnh cho trợ lý',
      );
      await _tap(tester, field);
      await tester.enterText(field, question);
      await _tap(tester, find.byIcon(Icons.send_rounded).hitTestable());
      expect(find.textContaining(answer), findsWidgets, reason: question);
    }

    await ask('Tìm vẽ biểu đồ', 'Việc con: Vẽ biểu đồ (đã xong)');
    await ask('Chiều nay có gì?', 'Buổi chiều hôm nay có 1 việc');
    await ask('Báo cáo thực tập có những việc con nào?', 'có 2 việc con');
    await _shot(tester, 'tro-ly-1');
    await ask('Lúc 9 giờ sáng mai có gì không?', 'Lúc 09:00 ngày mai có 1');
    await ask('Từ 14h đến 18h hôm nay có việc gì?', 'Từ 14:00 đến 18:00');
    await ask('Tìm phòng trọ', 'không thấy việc nào có "phòng trọ"');
    await _shot(tester, 'tro-ly-2');
  });

  testWidgets('dưới lịch: sửa, dời, xóa và hoàn tác', (tester) async {
    await tester.pumpWidget(
      MaterialApp(key: UniqueKey(), home: const RootScreen()),
    );
    await _settle(tester);
    final row = find.descendant(
      of: find.byType(SelectedDaySummary),
      matching: find.textContaining('Gặp giảng viên'),
    );
    final menu = find.byTooltip('Dời, sửa, xóa “Gặp giảng viên”');
    Finder item(String label) => find.descendant(
      of: find.byType(PopupMenuItem<ValueChanged<TaskModel>>),
      matching: find.text(label),
    );
    TaskModel? task() => LocalDb.getAllTasks()
        .where((t) => t.title == 'Gặp giảng viên')
        .firstOrNull;
    final due = task()!.dueDate!;

    await _tap(tester, menu);
    await _shot(tester, 'menu-lich');
    await _tap(tester, item('Sửa'));
    expect(find.byType(AddTaskScreen), findsOneWidget);
    await _tap(tester, find.byType(BackButton));

    await _tap(tester, menu);
    await _tap(tester, item('Dời'));
    final day = due.day == 15 ? 16 : 15;
    await _tap(
      tester,
      find
          .descendant(
            of: find.byType(CalendarDatePicker),
            matching: find.text('$day'),
          )
          .hitTestable(),
    );
    await _shot(tester, 'doi-ngay');
    await _tap(tester, find.text('OK'));
    await _tap(tester, find.text('OK'));
    expect(task()!.dueDate, DateTime(due.year, due.month, day, 15));
    await _tap(tester, find.text('Hoàn tác'));
    expect(task()!.dueDate, due);

    await _tap(tester, menu);
    await _tap(tester, item('Xóa'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Xóa'));
    expect(task(), isNull);
    expect(row, findsNothing);
    await _shot(tester, 'da-xoa');
    await _tap(tester, find.text('Hoàn tác'));
    expect(task(), isNotNull);
    expect(row, findsOneWidget);
    await _settle(tester, 1500);
  });
}
