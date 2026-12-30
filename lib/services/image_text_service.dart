import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/calendar_image_parser.dart';
import '../utils/image_crop.dart';

/// Nhận diện chữ trong ảnh chụp hoặc ảnh trong thư viện, chạy trên máy.
///
/// ML Kit chỉ có trên Android và iOS. Trên các nền tảng khác [isSupported] là
/// `false` và giao diện không hiện nút ảnh.
class ImageTextService {
  ImageTextService._();

  static bool get isSupported =>
      testPick != null || (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  /// Thay cho camera và cho ML Kit khi chạy test trên máy tính.
  @visibleForTesting
  static Future<String?> Function(ImageSource source)? testPick;
  @visibleForTesting
  static Future<List<OcrLine>> Function(String path, CropArea area)? testRead;

  /// Mở camera hoặc thư viện, trả về đường dẫn ảnh, hoặc `null` nếu người dùng
  /// hủy. Giữ ảnh lớn để cắt ra vẫn còn nét, nhưng không quá mức màn hình vẽ
  /// được.
  static Future<String?> pickImage(ImageSource source) async {
    final pick = testPick;
    if (pick != null) {
      return pick(source);
    }
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 4096,
      maxHeight: 4096,
      imageQuality: 92,
    );
    return picked?.path;
  }

  /// Đọc chữ trong phần [area] của ảnh, kèm vị trí từng dòng (để đọc được bảng
  /// và lưới lịch).
  static Future<List<OcrLine>> readLines(
    String path, {
    CropArea area = CropArea.whole,
  }) async {
    final read = testRead;
    if (read != null) {
      return read(path, area);
    }
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(await _input(path, area));
      return [
        for (final block in result.blocks)
          for (final line in block.lines)
            OcrLine(
              text: line.text,
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              right: line.boundingBox.right,
              bottom: line.boundingBox.bottom,
            ),
      ];
    } finally {
      await recognizer.close();
    }
  }

  /// Phần đã cắt chỉ nằm trong bộ nhớ, không ghi thêm tệp ảnh nào.
  static Future<InputImage> _input(String path, CropArea area) async {
    if (area.isWhole) {
      return InputImage.fromFilePath(path);
    }
    final source = await ImageCrop.decode(path);
    final ui.Image cropped;
    try {
      cropped = await ImageCrop.crop(source, area);
    } finally {
      source.dispose();
    }
    try {
      final pixels = await cropped.toByteData();
      return InputImage.fromBitmap(
        bitmap: pixels!.buffer.asUint8List(),
        width: cropped.width,
        height: cropped.height,
      );
    } finally {
      cropped.dispose();
    }
  }
}
