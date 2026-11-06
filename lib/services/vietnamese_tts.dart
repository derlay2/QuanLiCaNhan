import 'package:flutter_tts/flutter_tts.dart';

/// Đọc văn bản tiếng Việt bằng bộ đọc có sẵn của hệ điều hành.
///
/// Miễn phí và chạy offline, nhưng giọng phụ thuộc vào máy: cần có gói giọng
/// tiếng Việt trong engine TTS (trên Android thường là Google TTS).
class VietnameseTts {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  /// Trả về `false` nếu máy không có giọng tiếng Việt.
  Future<bool> _init() async {
    if (_ready) {
      return true;
    }

    final available = await _tts.isLanguageAvailable('vi-VN');
    if (available != true && available != 1) {
      return false;
    }
    await _tts.setLanguage('vi-VN');
    await _tts.setSpeechRate(0.5);
    _ready = true;
    return true;
  }

  /// Đọc [text]. Trả về `false` nếu không có giọng tiếng Việt trên máy.
  Future<bool> speak(String text) async {
    if (!await _init()) {
      return false;
    }
    await _tts.speak(text);
    return true;
  }

  Future<void> stop() => _tts.stop();

  Future<void> dispose() => _tts.stop();
}
