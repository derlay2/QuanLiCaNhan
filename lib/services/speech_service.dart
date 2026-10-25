import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class SpeechService {
  final SpeechToText _speechToText = SpeechToText();
  bool _isInitialized = false;

  bool get isListening => _speechToText.isListening;

  Future<bool> initialize() async {
    if (_isInitialized) {
      return true;
    }

    _isInitialized = await _speechToText.initialize();
    return _isInitialized;
  }

  /// [onResult] nhận cả kết quả tạm thời lẫn kết quả cuối (`isFinal`).
  Future<void> startListening({
    required void Function(String text, bool isFinal) onResult,
    String localeId = 'vi_VN',
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 4),
  }) async {
    final canListen = await initialize();
    if (!canListen) {
      throw StateError('Không thể sử dụng nhận diện giọng nói');
    }

    await _speechToText.listen(
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenFor: listenFor,
        pauseFor: pauseFor,
        partialResults: true,
        listenMode: ListenMode.dictation,
      ),
      onResult: (SpeechRecognitionResult result) {
        final text = result.recognizedWords.trim();
        if (text.isNotEmpty || result.finalResult) {
          onResult(text, result.finalResult);
        }
      },
    );
  }

  Future<void> stopListening() async {
    if (_speechToText.isListening) {
      await _speechToText.stop();
    }
  }

  Future<void> dispose() async {
    await _speechToText.cancel();
  }
}
