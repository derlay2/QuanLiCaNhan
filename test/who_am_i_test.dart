import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/services/image_text_service.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';
import 'package:quan_ly_ca_nhan/utils/calendar_image_parser.dart';
import 'package:quan_ly_ca_nhan/utils/image_crop.dart';
import 'package:quan_ly_ca_nhan/widgets/deadline_import_sheet.dart';

import 'test_helpers.dart';

/// Chụp ảnh phân công, app hỏi "Bạn là ai" rồi chỉ giữ việc của người đó.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    useMemoryKeyStore();
    await LocalDb.init(path: Directory.systemTemp.createTempSync('who_').path);
    await LocalDb.switchUser('who');
    await SettingsService.init();
    await SettingsService.switchUser('who');
  });
  late String photo;
  setUpAll(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(Colors.white, BlendMode.src);
    final image = await recorder.endRecording().toImage(40, 30);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    photo = '${Directory.systemTemp.createTempSync('photo_').path}/a.png';
    await File(photo).writeAsBytes(png!.buffer.asUint8List());
  });
  tearDown(() {
    ImageTextService.testPick = null;
    ImageTextService.testRead = null;
  });

  const question = 'Bạn là ai trong danh sách này?';

  /// Bấm rồi chờ việc ngoài khung hình (đọc tệp, giải mã ảnh) xong.
  Future<void> tapAndWait(WidgetTester tester, Finder tap, Finder wait) async {
    await tester.runAsync(() async {
      await tester.tap(tap);
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        if (i > 20 && wait.evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester, List<String> texts) async {
    tester.view.physicalSize = const Size(411, 890);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ImageTextService.testPick = (_) async => photo;
    ImageTextService.testRead = (_, area) async => [
      for (var i = 0; i < texts.length; i++)
        OcrLine(
          text: texts[i],
          left: 0,
          top: i * 40,
          right: 400,
          bottom: i * 40 + 20,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showDeadlineImportSheet(context, onChanged: () async {}),
            child: const Text('mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    await tapAndWait(tester, find.text('Chụp ảnh'), find.byType(RawImage));
    await tapAndWait(tester, find.text('Đọc ảnh'), find.textContaining('Nhận'));
  }

  Future<void> tapAndSave(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  const sample = [
    'Minh: Viết phần mở đầu trước 17h ngày 02/01',
    'Lan: Vẽ biểu đồ lớp trước 20h ngày 03/01',
    'Cả nhóm: Họp duyệt lần cuối lúc 9h ngày 06/01',
  ];

  testWidgets('bấm tên thì lọc, đổi người được, lần sau nhớ tên', (
    tester,
  ) async {
    await shoot(tester, sample);
    expect(find.text(question), findsOneWidget);
    expect(find.byIcon(Icons.history_rounded), findsNothing);
    await tapAndSave(tester, find.widgetWithText(ActionChip, 'Minh'));
    expect(find.text('Thêm 2 công việc'), findsOneWidget);
    expect(find.text('Viết phần mở đầu'), findsOneWidget);
    expect(find.text('Họp duyệt lần cuối'), findsOneWidget);
    expect(find.text('Vẽ biểu đồ lớp'), findsNothing);
    expect(SettingsService.assignmentName, 'Minh');

    await tester.tap(find.text('Đổi người'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history_rounded), findsOneWidget);
    await tapAndSave(tester, find.widgetWithText(ActionChip, 'Lan'));
    expect(find.text('Vẽ biểu đồ lớp'), findsOneWidget);
    expect(find.text('Viết phần mở đầu'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gõ tên: sai thì báo ngay, không dấu vẫn nhận', (tester) async {
    await shoot(tester, [
      'Tuấn: Viết báo cáo 17h ngày 02/01',
      'Hương: Làm slide 20h ngày 03/01',
    ]);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'Phong');
    await tester.tap(find.text('Lọc'));
    await tester.pumpAndSettle();
    expect(find.text('Không thấy tên này trong ảnh'), findsOneWidget);
    await tester.enterText(field, 'huong');
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.text('Lọc'));
    expect(find.text('Thêm 1 công việc'), findsOneWidget);
    expect(find.text('Làm slide'), findsOneWidget);
  });

  testWidgets('Lấy tất cả giữ nguyên mọi việc', (tester) async {
    await shoot(tester, sample);
    await tapAndSave(tester, find.text('Lấy tất cả'));
    expect(find.text('Thêm 3 công việc'), findsOneWidget);
    expect(find.text('Đổi người'), findsOneWidget);
  });

  testWidgets('ảnh không có tên người thì không hỏi', (tester) async {
    await shoot(tester, ['Nộp báo cáo 17h ngày 02/01']);
    expect(find.text(question), findsNothing);
    expect(find.text('Thêm 1 công việc'), findsOneWidget);
  });

  testWidgets('cắt lại: nhớ khung cũ và đọc lại, không phải chụp lại', (
    tester,
  ) async {
    await shoot(tester, sample);
    await tapAndSave(tester, find.widgetWithText(ActionChip, 'Minh'));
    var picks = 0;
    final areas = <CropArea>[];
    ImageTextService.testPick = (_) async {
      picks++;
      return photo;
    };
    ImageTextService.testRead = (_, area) async {
      areas.add(area);
      return const [
        OcrLine(
          text: 'Nộp báo cáo 17h ngày 02/01',
          left: 0,
          top: 0,
          right: 400,
          bottom: 20,
        ),
      ];
    };
    for (var i = 0; i < 2; i++) {
      await tapAndWait(tester, find.text('Cắt lại'), find.byType(RawImage));
      if (i == 0) {
        await tester.tap(find.byTooltip('Xoay ảnh'));
        await tester.pumpAndSettle();
      }
      await tapAndWait(
        tester,
        find.text('Đọc ảnh'),
        find.text('Thêm 1 công việc'),
      );
    }
    expect(picks, 0);
    expect(areas.map((a) => a.turns), [1, 1]);
    expect(find.text('Đổi người'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
