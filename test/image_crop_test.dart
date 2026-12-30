import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/screens/image_crop_screen.dart';
import 'package:quan_ly_ca_nhan/utils/image_crop.dart';

const _red = Color(0xFFFF0000);
const _green = Color(0xFF00FF00);
const _blue = Color(0xFF0000FF);
const _yellow = Color(0xFFFFFF00);

/// Ảnh ngang 80x40, bốn góc bốn màu: đỏ, xanh lá / xanh dương, vàng.
Future<ui.Image> _photo({double scale = 1}) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(scale);
  for (final (rect, color) in [
    (const Rect.fromLTWH(0, 0, 40, 20), _red),
    (const Rect.fromLTWH(40, 0, 40, 20), _green),
    (const Rect.fromLTWH(0, 20, 40, 20), _blue),
    (const Rect.fromLTWH(40, 20, 40, 20), _yellow),
  ]) {
    canvas.drawRect(rect, Paint()..color = color);
  }
  return recorder.endRecording().toImage(
    (80 * scale).round(),
    (40 * scale).round(),
  );
}

/// Màu ở giữa bốn góc phần tư của ảnh.
Future<List<Color>> _corners(ui.Image image) async {
  final data = (await image.toByteData())!;
  Color at(double x, double y) {
    final i =
        ((image.height * y).floor() * image.width + (image.width * x).floor()) *
        4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  }

  return [at(.25, .25), at(.75, .25), at(.25, .75), at(.75, .75)];
}

void main() {
  group('cắt đúng vùng', () {
    test('không cắt, không xoay thì giữ nguyên', () async {
      final out = await ImageCrop.crop(await _photo(), CropArea.whole);
      expect((out.width, out.height), (80, 40));
      expect(await _corners(out), [_red, _green, _blue, _yellow]);
    });

    test('xoay từng 90° theo chiều kim đồng hồ', () async {
      final photo = await _photo();
      var area = CropArea.whole;
      for (final (size, colors) in [
        ((40, 80), [_blue, _red, _yellow, _green]),
        ((80, 40), [_yellow, _blue, _green, _red]),
        ((40, 80), [_green, _yellow, _red, _blue]),
        ((80, 40), [_red, _green, _blue, _yellow]),
      ]) {
        area = area.rotated();
        final out = await ImageCrop.crop(photo, area);
        expect((out.width, out.height), size);
        expect(await _corners(out), colors);
      }
      expect(area.isWhole, isTrue);
    });

    test('cắt rồi xoay vẫn ra đúng phần đã chọn', () async {
      final photo = await _photo();
      var area = const CropArea(rect: Rect.fromLTRB(.5, 0, 1, .5));
      for (var i = 0; i < 4; i++) {
        final out = await ImageCrop.crop(photo, area);
        expect((await _corners(out)).toSet(), {_green}, reason: 'xoay $i lần');
        area = area.rotated();
      }
    });

    test('ảnh lớn: cắt từ ảnh gốc, chỉ thu nhỏ khi vượt giới hạn', () async {
      final photo = await _photo(scale: 50); // 4000 x 2000
      final whole = await ImageCrop.crop(photo, CropArea.whole);
      expect((whole.width, whole.height), (3000, 1500));
      final half = await ImageCrop.crop(
        photo,
        const CropArea(rect: Rect.fromLTRB(0, 0, .5, .5)),
      );
      expect((half.width, half.height), (2000, 1000), reason: 'giữ độ nét');
    });
  });

  group('màn hình cắt', () {
    late String path;
    setUpAll(() async {
      final png = await (await _photo(
        scale: 10,
      )).toByteData(format: ui.ImageByteFormat.png);
      path = '${Directory.systemTemp.createTempSync('crop_').path}/a.png';
      await File(path).writeAsBytes(png!.buffer.asUint8List());
    });

    CropArea? result;
    Future<Rect> open(WidgetTester tester, {String? file}) async {
      tester.view.physicalSize = const Size(411, 890);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 36, bottom: 48);
      tester.view.padding = const FakeViewPadding(top: 36, bottom: 48);
      addTearDown(tester.view.reset);
      result = null;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showImageCrop(context, file ?? path),
              child: const Text('mở'),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('mở'));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
              i > 20) {
            break;
          }
        }
      });
      await tester.pumpAndSettle();
      return file == null ? tester.getRect(find.byType(RawImage)) : Rect.zero;
    }

    Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
      final finger = await tester.startGesture(from);
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(by / 10);
        await tester.pump();
      }
      await finger.up();
      await tester.pump();
    }

    Future<Rect> read(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.tap(find.text('Đọc ảnh'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      return result!.rect;
    }

    testWidgets('bấm Đọc ảnh ngay thì giữ cả ảnh, nút không bị che', (
      tester,
    ) async {
      await open(tester);
      final button = tester.getRect(find.byType(FilledButton));
      expect(button.bottom, lessThanOrEqualTo(890 - 48));
      await read(tester);
      expect(result!.isWhole, isTrue);
    });

    testWidgets('kéo góc, kéo cạnh, dời khung', (tester) async {
      final photo = await open(tester);
      final w = photo.width, h = photo.height;
      await drag(tester, photo.topLeft, Offset(w * .25, h * .25));
      await drag(tester, photo.centerRight, Offset(-w * .25, 0));
      await drag(tester, photo.center, Offset(w * .1, -h));
      final rect = await read(tester);
      expect(rect.left, closeTo(.35, .01));
      expect(rect.right, closeTo(.85, .01));
      expect(rect.top, closeTo(0, .01), reason: 'không ra ngoài ảnh');
      expect(rect.bottom, closeTo(.75, .01));
    });

    testWidgets('khung không lật ngược hay bé quá, Cả ảnh đặt lại', (
      tester,
    ) async {
      final photo = await open(tester);
      await drag(tester, photo.topLeft, const Offset(900, 900));
      await tester.tap(find.text('Cả ảnh'));
      await tester.pump();
      await drag(tester, photo.bottomRight, const Offset(-900, -900));
      final rect = await read(tester);
      expect(rect.left, 0);
      expect(rect.width * photo.width, closeTo(64, 1));
      expect(rect.height * photo.height, closeTo(64, 1));
    });

    testWidgets('xoay rồi đọc; quay lại thì không trả gì', (tester) async {
      final photo = await open(tester);
      await tester.tap(find.byTooltip('Xoay ảnh'));
      await tester.pumpAndSettle();
      final turned = tester.getRect(find.byType(RawImage));
      expect(photo.width, greaterThan(photo.height));
      expect(turned.height, greaterThan(turned.width));
      await read(tester);
      expect(result!.turns, 1);

      await open(tester);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });

    testWidgets('tệp hỏng thì báo, không treo', (tester) async {
      final bad = File('${File(path).parent.path}/hong.jpg')
        ..writeAsStringSync('khong phai anh');
      await open(tester, file: bad.path);
      expect(find.text('Không mở được ảnh này.'), findsOneWidget);
    });
  });
}
