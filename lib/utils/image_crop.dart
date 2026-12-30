import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

/// Vùng được giữ lại của một ảnh: xoay trước, cắt sau.
class CropArea {
  const CropArea({
    this.rect = const ui.Rect.fromLTWH(0, 0, 1, 1),
    this.turns = 0,
  });

  static const whole = CropArea();

  /// Khung cắt trên ảnh đã xoay, theo tỉ lệ 0..1 của mỗi cạnh.
  final ui.Rect rect;

  /// Số lần xoay 90° theo chiều kim đồng hồ.
  final int turns;

  bool get isWhole => turns == 0 && isFullFrame;

  bool get isFullFrame =>
      rect.left <= 0 && rect.top <= 0 && rect.right >= 1 && rect.bottom >= 1;

  /// Xoay ảnh thêm 90°; khung vẫn ôm đúng phần ảnh đang chọn.
  CropArea rotated() => CropArea(
    rect: ui.Rect.fromLTRB(
      1 - rect.bottom,
      rect.left,
      1 - rect.top,
      rect.right,
    ),
    turns: (turns + 1) % 4,
  );
}

class ImageCrop {
  ImageCrop._();

  /// Cạnh dài nhất của ảnh đưa vào bộ đọc chữ, để không tốn quá nhiều bộ nhớ.
  static const maxSide = 3000.0;

  /// Giải mã ảnh, đã xoay đúng chiều theo thông tin máy ảnh ghi trong tệp.
  static Future<ui.Image> decode(String path) async {
    final codec = await ui.instantiateImageCodec(
      await File(path).readAsBytes(),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// Phần ảnh trong [area]. Cắt từ ảnh gốc rồi mới thu nhỏ, nên chữ trong khung
  /// nét hơn so với thu nhỏ cả ảnh.
  static Future<ui.Image> crop(ui.Image source, CropArea area) async {
    final sideways = area.turns.isOdd;
    final width = (sideways ? source.height : source.width).toDouble();
    final height = (sideways ? source.width : source.height).toDouble();
    final kept = ui.Rect.fromLTRB(
      area.rect.left.clamp(0, 1) * width,
      area.rect.top.clamp(0, 1) * height,
      area.rect.right.clamp(0, 1) * width,
      area.rect.bottom.clamp(0, 1) * height,
    );
    final scale = math.min(1.0, maxSide / kept.longestSide);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..scale(scale)
      ..translate(-kept.left, -kept.top);
    switch (area.turns) {
      case 1:
        canvas.translate(width, 0);
      case 2:
        canvas.translate(width, height);
      case 3:
        canvas.translate(0, height);
    }
    canvas
      ..rotate(area.turns * math.pi / 2)
      ..drawImage(
        source,
        ui.Offset.zero,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        math.max(1, (kept.width * scale).round()),
        math.max(1, (kept.height * scale).round()),
      );
    } finally {
      picture.dispose();
    }
  }
}
