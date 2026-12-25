import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/task_money.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/screens/home_screen.dart';
import 'package:quan_ly_ca_nhan/widgets/task_card.dart';

import 'test_helpers.dart';

/// Luồng thật ở trang chính: xong việc, hỏi tiền, ghi, hoàn tác.
void main() {
  var user = 0;

  setUpAll(() async {
    useMemoryKeyStore();
    // Trang chính tắt giọng đọc khi đóng.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (_) async => 1,
        );
    final dir = Directory.systemTemp.createTempSync('home_money_');
    await LocalDb.init(path: dir.path);
  });
  setUp(() async {
    user++;
    await LocalDb.switchUser('h$user');
    await ExpenseDb.switchUser('h$user');
  });

  /// Chờ cả việc ghi Hive lẫn hoạt ảnh.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Đóng màn hình và chờ ghi xong, để ca sau mở kho dữ liệu khác được.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    await settle(tester);
  }

  /// Ghi Hive phải chạy ngoài đồng hồ giả của test, nếu không sẽ treo.
  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() => tester.tap(finder));
    await settle(tester);
  }

  Future<void> openAndComplete(WidgetTester tester, String title) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => LocalDb.createTask(
        title: title,
        dueDate: DateTime.now().add(const Duration(minutes: 1)),
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    await press(tester, find.textContaining('/1 việc'));
    final card = tester.widget<TaskCard>(find.byType(TaskCard).first);
    // Không chờ: lời gọi này chỉ xong khi người dùng trả lời bảng hỏi.
    await tester.runAsync(() async {
      card.onToggleCompleted();
    });
    await settle(tester);
  }

  testWidgets('ghi khoản chi rồi hoàn tác thì cả hai cùng trở lại', (
    tester,
  ) async {
    await openAndComplete(tester, 'Đóng tiền điện 500k');
    expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
    expect(ExpenseDb.getAll(), isEmpty, reason: 'chưa bấm thì chưa ghi');

    await press(tester, find.text('Ghi chi'));
    expect(ExpenseDb.getAll().single.amount, 500000);
    expect(find.textContaining('đã ghi chi 500.000'), findsOneWidget);
    expect(find.textContaining('Hôm nay đã chi 500.000'), findsOneWidget);

    await press(tester, find.text('Hoàn tác'));
    expect(LocalDb.getAllTasks().single.isCompleted, isFalse);
    expect(ExpenseDb.getAll(), isEmpty);
    await close(tester);
  });

  testWidgets('bấm "Không ghi" thì nhớ, và việc vẫn xong', (tester) async {
    await openAndComplete(tester, 'Đóng tiền điện 500k');
    await press(tester, find.text('Không ghi'));
    expect(ExpenseDb.getAll(), isEmpty);
    expect(TaskMoney.skips('Đóng tiền điện'), 1);
    expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
    await close(tester);
  });

  testWidgets('việc thường thì không hỏi', (tester) async {
    await openAndComplete(tester, 'Họp nhóm');
    expect(find.text('Không ghi'), findsNothing);
    expect(find.text('Hoàn tác'), findsOneWidget);
    await close(tester);
  });
}
