import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/widgets/deadline_import_sheet.dart';
import 'package:quan_ly_ca_nhan/widgets/workout_schedule_sheet.dart';

import 'test_helpers.dart';

/// Nút ở đáy bảng trượt không được nằm dưới thanh điều hướng hay bàn phím.
void main() {
  const size = Size(411, 890);
  const statusBar = 36.0;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    useMemoryKeyStore();
    await LocalDb.init(path: Directory.systemTemp.createTempSync('nav_').path);
    await LocalDb.switchUser('nav');
  });

  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext) show, {
    required double bar,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = FakeViewPadding(top: statusBar, bottom: bar);
    tester.view.padding = FakeViewPadding(top: statusBar, bottom: bar);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  // 48: thanh 3 nút, 24: vạch vuốt, 0: không có thanh điều hướng.
  for (final bar in [48.0, 24.0, 0.0]) {
    testWidgets('Nhập công việc: nút nằm trên thanh cao $bar', (tester) async {
      await open(
        tester,
        (context) => showDeadlineImportSheet(context, onChanged: () async {}),
        bar: bar,
      );
      await tester.enterText(
        find.byType(TextField),
        [for (var i = 1; i <= 6; i++) 'Việc số $i lúc 9h ngày mai'].join('\n'),
      );
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Thêm 6 công việc');
      final gap = size.height - tester.getRect(button).bottom;
      expect(gap, greaterThanOrEqualTo(bar + 8));
      expect(gap, lessThan(bar + 32), reason: 'không chừa thừa');

      // Bàn phím che cả thanh điều hướng: nút nằm ngay trên bàn phím.
      const keyboard = 320.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      tester.view.padding = const FakeViewPadding(top: statusBar);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final above = size.height - keyboard - tester.getRect(button).bottom;
      expect(above, inInclusiveRange(8, 32));
      expect(button.hitTestable(), findsOneWidget);
    });

    testWidgets('Thêm lịch tập: nút nằm trên thanh cao $bar', (tester) async {
      await open(
        tester,
        (context) => showWorkoutScheduleSheet(
          context,
          plan: HealthCoach.createPlan(_profile),
          sessionMinutes: 30,
        ),
        bar: bar,
      );
      final button = find.ancestor(
        of: find.textContaining(' buổi tập'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      final gap = size.height - tester.getRect(button).bottom;
      expect(gap, greaterThanOrEqualTo(bar + 8));
      expect(gap, lessThan(bar + 32), reason: 'không chừa thừa');
    });
  }
}

const _profile = HealthProfile(
  heightCm: 170,
  weightKg: 65,
  age: 25,
  gender: HealthGender.man,
);
