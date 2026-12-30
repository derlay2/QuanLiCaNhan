import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/screens/root_screen.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_assistant_chat.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_widgets.dart';
import 'package:quan_ly_ca_nhan/widgets/home/week_calendar.dart';

import 'test_helpers.dart';

final _button = find.byTooltip('Trợ lý').hitTestable();
final _close = find.byTooltip('Đóng trợ lý');
final _field = find.widgetWithText(TextField, 'Hỏi hoặc ra lệnh cho trợ lý');
final _chat = find.byType(HomeAssistantChat);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    useMemoryKeyStore();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (_) async => 1,
        );
    final dir = Directory.systemTemp.createTempSync('bubble_');
    await LocalDb.init(path: dir.path);
    await LocalDb.switchUser('bubble');
    await ExpenseDb.switchUser('bubble');
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(WidgetTester tester, {Size size = const Size(411, 914)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester
        .pumpWidget(const MaterialApp(home: RootScreen()))
        .then((_) => settle(tester));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('trang chủ: khung chat ẩn, nút thêm việc nằm trong trang', (
    tester,
  ) async {
    await open(tester);
    expect(_chat, findsNothing);
    expect(_button, findsOneWidget);
    expect(find.text('Thêm công việc').hitTestable(), findsOneWidget);
    await tap(tester, find.text('Thêm công việc'));
    expect(find.text('Thêm công việc'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
    await end(tester);
  });

  testWidgets('bung ra từ góc nút, rồi cao gần hết màn hình', (tester) async {
    await open(tester);
    final from = tester.getCenter(_button);
    await tester.tap(_button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final early = tester.getRect(_chat);
    expect(early.contains(from), isTrue);
    expect(early.width, lessThan(300));
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getRect(_chat).width, greaterThan(early.width));
    await settle(tester);
    final full = tester.getRect(_chat);
    expect(full.width, 411 - 16);
    expect(full.height, greaterThan(700));
    expect(_button, findsNothing);
    await end(tester);
  });

  testWidgets('đóng bằng nút, bấm ra ngoài, phím Quay lại; đoạn chat còn', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, _button);
    await tester.enterText(_field, 'Tuần này có gì vậy');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(find.text('Tuần này có gì vậy'), findsOneWidget);

    await tap(tester, _close);
    expect(_chat, findsNothing);
    await tap(tester, _button);
    expect(find.text('Tuần này có gì vậy'), findsOneWidget);

    await tester.tapAt(const Offset(200, 2));
    await settle(tester);
    expect(_chat, findsNothing);

    await tap(tester, _button);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(_chat, findsNothing);
    expect(find.byType(RootScreen), findsOneWidget);
    await end(tester);
  });

  testWidgets('đang mở chat mà sang tab khác: Quay lại không đóng ngầm', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, _button);
    Finder tab(String name) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(name),
    );
    await tap(tester, tab('Chi tiêu'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tap(tester, tab('Công việc'));
    expect(_chat, findsOneWidget);
    await end(tester);
  });

  testWidgets('bàn phím mở: ô gõ và đoạn chat vẫn thấy, kể cả máy nhỏ', (
    tester,
  ) async {
    await open(tester, size: const Size(360, 640));
    await tap(tester, _button);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await settle(tester);
    expect(_field.hitTestable(), findsOneWidget);
    expect(tester.getRect(_field).bottom, lessThanOrEqualTo(640 - 260));
    expect(tester.takeException(), isNull);
    await end(tester);
  });

  testWidgets('mở danh sách công việc thì nút tròn không che', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Công việc của bạn'));
    expect(_button, findsNothing);
    await end(tester);
  });

  testWidgets('lịch luôn mở, không còn nút thu gọn', (tester) async {
    await open(tester, size: const Size(411, 1800));
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.byType(ReminderCalendar), findsOneWidget);
    await tap(tester, find.text('Tuần'));
    expect(find.byType(WeekCalendar), findsOneWidget);
    await end(tester);
  });
}
