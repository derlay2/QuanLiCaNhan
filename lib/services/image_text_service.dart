import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/calendar_image_parser.dart';

/// Nhận diện chữ trong ảnh chụp hoặc ảnh trong thư viện, chạy trên máy.
///
/// ML Kit chỉ có trên Android và iOS. Trên các nền tảng khác [isSupported] là
/// `false` và giao diện không hiện nút ảnh.
class ImageTextService {
  ImageTextService._();

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Như [recognizeFromImage] nhưng trả về từng dòng chữ kèm vị trí trên ảnh,
  /// để đọc được lưới lịch (xem `CalendarImageParser`).
  static Future<List<OcrLine>?> recognizeLinesFromImage(
    ImageSource source,
  ) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      imageQuality: 90,
    );
    if (picked == null) {
      return null;
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(picked.path),
      );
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

  /// Mở camera hoặc thư viện, trả về toàn bộ chữ nhận được (có xuống dòng),
  /// hoặc `null` nếu người dùng hủy chọn ảnh.
  static Future<String?> recognizeFromImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      imageQuality: 90,
    );
    if (picked == null) {
      return null;
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(picked.path),
      );
      return result.text;
    } finally {
      await recognizer.close();
    }
  }
}
