import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/screens/root_screen.dart';
import 'package:quan_ly_ca_nhan/utils/deadline_extractor.dart';

import 'test_helpers.dart';

/// Hai lỗi gặp khi chụp ảnh cho tài liệu hướng dẫn.
void main() {
  group('dán hạn chót không ghi năm', () {
    final now = DateTime(2026, 12, 26, 16, 30);
    List<DateTime> due(String text, [DateTime? at]) => [
      for (final item in DeadlineExtractor.extract(text, now: at ?? now))
        item.dueDate,
    ];

    test('cuối tháng 12, ngày đầu năm được hiểu là năm sau', () {
      expect(due('Thi Toán ngày 5/1 lúc 7h30'), [DateTime(2027, 1, 5, 7, 30)]);
      expect(due('Nộp đồ án ngày 10 tháng 2 lúc 17h'), [
        DateTime(2027, 2, 10, 17),
      ]);
    });

    test('dòng trong bảng Excel cũng vậy', () {
      final found = DeadlineExtractor.extractFromRows([
        ['1', 'Thi Toán', '5/1', '7h30'],
      ], now: now);
      expect(found.single.title, 'Thi Toán');
      expect(found.single.dueDate, DateTime(2027, 1, 5, 7, 30));
    });

    test('tin nhắn cũ vẫn bị bỏ qua', () {
      expect(due('Nộp báo cáo ngày 10/12 lúc 17h'), isEmpty);
      expect(due('Nộp báo cáo ngày 20/11 lúc 17h'), isEmpty);
      expect(due('Họp nhóm ngày 25 lúc 9h'), isEmpty);
      expect(due('Họp nhóm ngày 26/12 lúc 9h'), isEmpty);
      // Đầu năm, hạn vừa qua không được thành việc của năm sau.
      expect(
        due('Thi Toán ngày 5/1 lúc 7h30', DateTime(2027, 1, 10, 8)),
        isEmpty,
      );
    });

    test('đã ghi năm thì theo đúng năm đó', () {
      expect(due('Thi Toán ngày 5/1/2026 lúc 7h30'), isEmpty);
      expect(due('Thi Toán ngày 5/1/2027 lúc 7h30'), [
        DateTime(2027, 1, 5, 7, 30),
      ]);
    });
  });

  group('bàn phím mở', () {
    setUpAll(() async {
      useMemoryKeyStore();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'),
            (_) async => 1,
          );
      final dir = Directory.systemTemp.createTempSync('keyboard_');
      await LocalDb.init(path: dir.path);
      await LocalDb.switchUser('kb');
      await ExpenseDb.switchUser('kb');
    });

    for (final (tab, name, button) in [
      ('Công việc', 'Trợ lý', find.byTooltip('Trợ lý')),
      ('Chi tiêu', 'Thêm khoản', find.text('Thêm khoản')),
    ]) {
      testWidgets('"$name" nhường chỗ rồi hiện lại', (tester) async {
        tester.view.physicalSize = const Size(411, 914);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const MaterialApp(home: RootScreen()));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(tab),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(button.hitTestable(), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 336);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(button.hitTestable(), findsNothing);

        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(button.hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  });
}
