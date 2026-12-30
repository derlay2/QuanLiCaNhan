import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/screens/add_task_screen.dart';
import 'package:quan_ly_ca_nhan/screens/home_screen.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_widgets.dart';

import 'test_helpers.dart';

void main() {
  var user = 0;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    useMemoryKeyStore();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (_) async => 1,
        );
    await LocalDb.init(path: Directory.systemTemp.createTempSync('lich_').path);
  });

  setUp(() async {
    user++;
    await LocalDb.switchUser('lich$user');
    await ExpenseDb.switchUser('lich$user');
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.runAsync(() => tester.tap(finder));
    await settle(tester);
  }

  /// Một việc lúc 10:20 hôm nay, trang chủ đủ cao để thấy cả lịch.
  Future<TaskModel> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final task = (await tester.runAsync(
      () => LocalDb.createTask(
        title: 'Họp nhóm',
        dueDate: DateTime(now.year, now.month, now.day, 10, 20),
      ),
    ))!;
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    return task;
  }

  /// Chờ thanh Hoàn tác đóng hẳn rồi mới bỏ màn hình.
  Future<void> close(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  final row = find.descendant(
    of: find.byType(SelectedDaySummary),
    matching: find.textContaining('Họp nhóm'),
  );
  final menu = find.byTooltip('Dời, sửa, xóa “Họp nhóm”');

  Finder item(String label) => find.descendant(
    of: find.byType(PopupMenuItem<ValueChanged<TaskModel>>),
    matching: find.text(label),
  );

  testWidgets('thanh trên: icon app và ô tìm kiếm không bị che', (
    tester,
  ) async {
    await open(tester);
    for (final width in [360.0, 411.0, 1000.0]) {
      tester.view.physicalSize = Size(width, 2400);
      await settle(tester);
      expect(find.text('Quản lý cá nhân'), findsNothing);
      final icon = tester.getRect(find.bySemanticsLabel('Quản lý cá nhân'));
      final search = tester.getRect(
        find.widgetWithText(TextField, 'Tìm việc').first,
      );
      final menu = tester.getRect(find.byIcon(Icons.menu_rounded));
      final sync = tester.getRect(find.byIcon(Icons.cloud_off_rounded).first);
      expect(icon.size, const Size(38, 38));
      expect(icon.left, greaterThan(menu.right));
      expect(search.left, greaterThan(icon.right));
      expect(search.right, lessThan(sync.left));
      expect(search.width, greaterThanOrEqualTo(140), reason: 'rộng $width');
      // Phông giả của test rộng gấp đôi phông thật nên dòng hạn chót trong thẻ
      // việc báo tràn; ở đây chỉ xét thanh trên.
      tester.takeException();
    }
    await close(tester);
  });

  testWidgets('bấm vào việc hoặc chọn Sửa thì mở màn hình sửa', (tester) async {
    await open(tester);
    await press(tester, row);
    expect(find.byType(AddTaskScreen), findsOneWidget);
    await press(tester, find.byType(BackButton));
    await press(tester, menu);
    await press(tester, item('Sửa'));
    expect(find.byType(AddTaskScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('Dời: chọn ngày giờ, hoàn tác được, bỏ dở thì giữ nguyên', (
    tester,
  ) async {
    final task = await open(tester);
    final due = task.dueDate!;
    await press(tester, menu);
    await press(tester, item('Dời'));
    await press(tester, find.text('Cancel'));
    expect(LocalDb.getTask(task.id)!.dueDate, due);

    final day = due.day == 15 ? 16 : 15;
    await press(tester, menu);
    await press(tester, item('Dời'));
    await press(
      tester,
      find
          .descendant(
            of: find.byType(CalendarDatePicker),
            matching: find.text('$day'),
          )
          .hitTestable(),
    );
    await press(tester, find.text('OK'));
    expect(find.text('Dời sang giờ'), findsOneWidget);
    await press(tester, find.text('OK'));
    expect(
      LocalDb.getTask(task.id)!.dueDate,
      DateTime(due.year, due.month, day, 10, 20),
    );
    expect(row, findsNothing);

    await press(tester, find.text('Hoàn tác'));
    expect(LocalDb.getTask(task.id)!.dueDate, due);
    expect(row, findsOneWidget);
    await close(tester);
  });

  testWidgets('Xóa: hỏi lại, hoàn tác được', (tester) async {
    final task = await open(tester);
    await press(tester, menu);
    await press(tester, item('Xóa'));
    expect(find.text('Xóa công việc?'), findsOneWidget);
    await press(tester, find.text('Hủy'));
    expect(LocalDb.getTask(task.id), isNotNull);

    await press(tester, menu);
    await press(tester, item('Xóa'));
    await press(tester, find.widgetWithText(FilledButton, 'Xóa'));
    expect(LocalDb.getTask(task.id), isNull);
    expect(row, findsNothing);
    await press(tester, find.text('Hoàn tác'));
    expect(LocalDb.getTask(task.id), isNotNull);
    expect(row, findsOneWidget);
    await close(tester);
  });
}
