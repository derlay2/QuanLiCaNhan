import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_llama/flutter_edge_ai_llama.dart';
import 'package:path_provider/path_provider.dart';

import '../ai/life_assistant.dart';
import '../ai/llm_guard.dart';
import '../ai/task_advisor.dart';
import '../models/task_model.dart';
import '../utils/app_log.dart';
import 'settings_service.dart';

/// Trợ lý AI chạy hoàn toàn trên máy (GGUF qua llama.cpp), không gọi API ngoài.
///
/// Model Qwen2.5 1.5B (~1.1 GB, Q4_K_M) chỉ tải một lần khi dùng lần đầu, sau đó chạy offline.
class LocalAssistantLlm {
  static const modelFileName = 'qwen2.5-1.5b-instruct-q4_k_m.gguf';

  /// Ghim đúng một bản trên Hugging Face, để tệp không đổi ngoài ý muốn.
  static const modelRevision = '91cad51170dc346986eccefdc2dd33a9da36ead9';
  static const modelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/'
      '$modelRevision/$modelFileName';

  /// Địa chỉ của bản app cũ. Chỉ dùng để nhận lại tệp đã tải, không tải mới.
  static const _legacyModelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/'
      '$modelFileName';

  static const modelBytes = 1117320736;
  static const modelSha256 =
      '6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e';

  /// Chỉ dẫn cố định: model chỉ giải thích thứ tự đã cho, không tự đổi thứ tự.
  static const systemInstruction =
      'Bạn là trợ lý quản lý công việc cá nhân. Chỉ trả lời bằng tiếng Việt. '
      'Giữ nguyên thứ tự công việc đã cho, không thêm hay bớt công việc. '
      'Trả lời ngắn gọn, tối đa 3 câu.';

  static bool _initialized = false;

  static Future<void> _initialize() async {
    if (_initialized) {
      return;
    }
    await FlutterEdgeAi.initialize(
      inferenceEngines: const [LlamaEngineProvider()],
    );
    _initialized = true;
  }

  /// Phần trăm tải model (null khi không tải). Giao diện đọc giá trị này để hiện tiến độ.
  static final ValueNotifier<int?> downloadProgress = ValueNotifier<int?>(null);

  /// Tên file model tự huấn luyện, đặt trong thư mục ngoài của app trên Android:
  /// `adb push model-q4_k_m.gguf <thư mục>/qwen-assistant.gguf`.
  static const localFileName = 'qwen-assistant.gguf';

  /// Đường dẫn file model nội bộ nếu đã đặt sẵn trên máy, ngược lại `null`.
  static Future<String?> _localModelPath() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final dir = await getExternalStorageDirectory();
      if (dir == null) {
        return null;
      }
      final file = File('${dir.path}/$localFileName');
      return await file.exists() ? file.path : null;
    } catch (_) {
      return null;
    }
  }

  /// `true` khi phải tải model (~1,1 GB) từ mạng. Giao diện hỏi người dùng trước
  /// rồi mới gọi model.
  static Future<bool> needsDownload() async {
    await _initialize();
    return await _localModelPath() == null &&
        !await FlutterEdgeAi.isModelInstalled(modelFileName);
  }

  static Future<void>? _installing;

  /// Cài một lần cho mỗi phiên chạy; lỗi thì lần gọi sau thử lại.
  static Future<void> _ensureInstalled() async {
    final installing = _installing ??= _install();
    try {
      await installing;
    } catch (_) {
      _installing = null;
      rethrow;
    }
  }

  static Future<void> _install() async {
    await _initialize();
    final localPath = await _localModelPath();
    // Gọi install để đặt model này làm active; model đã có sẵn thì không tải lại.
    // Ưu tiên file tự huấn luyện trên máy; nếu không có thì tải model gốc từ mạng.
    try {
      final builder = FlutterEdgeAi.installModel(
        modelType: ModelType.general,
        fileType: ModelFileType.gguf,
      );
      if (localPath != null) {
        await builder.fromFile(localPath).install();
        return;
      }
      // Địa chỉ ghi lại trước khi tải: thư viện coi địa chỉ khác là model khác
      // và sẽ tải lại 1,1 GB.
      final url = await FlutterEdgeAi.isModelInstalled(modelFileName)
          ? SettingsService.modelUrl ?? _legacyModelUrl
          : modelUrl;
      await SettingsService.setModelUrl(url);
      final installation = await builder
          .fromNetwork(url, expectedSize: modelBytes)
          .withProgress((percent) => downloadProgress.value = percent)
          .install();
      if (SettingsService.verifiedModelSha256 != modelSha256) {
        final paths = await FlutterEdgeAiPlugin.instance.modelManager
            .getModelFilePaths(installation.spec);
        await _verify(paths!.values.first);
        await SettingsService.setVerifiedModelSha256(modelSha256);
      }
    } finally {
      downloadProgress.value = null;
    }
  }

  /// Tệp không đúng mã SHA-256 thì xóa và báo lỗi, không nạp vào máy.
  static Future<void> _verify(String path) async {
    if (await sha256OfFile(path) == modelSha256) {
      return;
    }
    await FlutterEdgeAi.uninstallModel(modelFileName);
    throw StateError('Tệp trợ lý tải về không đúng mã kiểm tra, đã xóa.');
  }

  /// Tính trong isolate riêng vì tệp hơn 1 GB sẽ làm đứng giao diện.
  @visibleForTesting
  static Future<String> sha256OfFile(String path) => Isolate.run(
    () async => '${await sha256.bind(File(path).openRead()).first}',
  );

  /// Giải thích thứ tự công việc đã được [TaskAdvisor] tính sẵn.
  static Stream<String> adviseTasks(List<TaskModel> tasks) {
    return reply(TaskAdvisor.promptFor(TaskAdvisor.rank(tasks)));
  }

  /// Chỉ dẫn cho việc tóm tắt từng thông báo Gmail: một câu, chỉ dựa trên nội dung đã cho.
  static const itemInstruction =
      'Bạn tóm tắt một thông báo email cho người dùng. Chỉ trả lời bằng tiếng Việt, '
      'đúng một câu. Không mở đầu bằng "Thông báo", không dùng gạch đầu dòng hay tiêu đề. '
      'Chỉ dựa trên nội dung được cung cấp, không bịa thêm. '
      'Giữ nguyên ngày, giờ và số tiền nếu có trong thông báo.';

  /// Chỉ dẫn cho hỏi đáp: chỉ trả lời dựa trên dữ liệu đã cho.
  static const assistantInstruction =
      'Bạn là trợ lý cá nhân quản lý công việc, chi tiêu và kế hoạch tập luyện. '
      'Chỉ trả lời bằng tiếng Việt, chỉ dựa trên dữ liệu được cung cấp, không bịa '
      'thêm. Không đưa ra chẩn đoán y tế. Trả lời ngắn gọn, tối đa 3 câu.';

  /// Trả lời câu hỏi [question] theo từng token, dựa trên [data].
  static Stream<String> answer(String question, LifeData data) {
    return reply(
      LifeAssistant.promptFor(question, data),
      instruction: assistantInstruction,
    );
  }

  /// Gom toàn bộ câu trả lời rồi kiểm tra ngày/giờ có nằm trong [source] không.
  /// Trả về `null` nếu không bám dữ liệu, để giao diện hiện danh sách gốc.
  static Future<String?> replyChecked(
    String prompt, {
    required String source,
    String? instruction,
    bool requireSourceWords = false,
  }) async {
    final buffer = StringBuffer();
    await for (final token in reply(prompt, instruction: instruction)) {
      buffer.write(token);
    }
    final text = buffer.toString().trim();
    if (text.isEmpty || !LlmGuard.isGrounded(text, source)) {
      return null;
    }
    if (requireSourceWords && !LlmGuard.hasOnlySourceWords(text, source)) {
      return null;
    }
    return text;
  }

  /// Gom toàn bộ đầu ra của model rồi trả về một lần, để kiểm tra trước khi hiển thị.
  static Future<String> replyAll(
    String prompt, {
    String? instruction,
    double? temperature,
  }) async {
    final buffer = StringBuffer();
    await for (final token in reply(
      prompt,
      instruction: instruction,
      temperature: temperature,
    )) {
      buffer.write(token);
    }
    return buffer.toString();
  }

  /// Giữ model trong bộ nhớ một lúc sau câu trả lời cuối, để câu hỏi tiếp theo
  /// không phải nạp lại từ đầu; sau đó đóng để trả RAM cho máy.
  static const _idleTimeout = Duration(minutes: 2);
  static Timer? _idleTimer;
  static int _running = 0;

  static void _closeWhenIdle(InferenceModel model) {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, () async {
      if (_running > 0) {
        return;
      }
      try {
        await model.close();
      } catch (error, stackTrace) {
        AppLog.error('LocalAssistantLlm.close', error, stackTrace);
      }
    });
  }

  /// Trả lời [prompt] theo từng token.
  static Stream<String> reply(
    String prompt, {
    String? instruction,
    double? temperature,
  }) async* {
    _running++;
    _idleTimer?.cancel();
    InferenceModel? model;
    try {
      await _ensureInstalled();
      model = await FlutterEdgeAi.getActiveModel(maxTokens: 2048);
      final chat = await model.openChat(
        systemInstruction: instruction ?? systemInstruction,
        temperature: temperature,
        maxOutputTokens: 160,
      );
      try {
        await chat.addQuery(Message.text(text: prompt, isUser: true));
        await for (final response in chat.generateChatResponseAsync()) {
          if (response is TextResponse) {
            yield response.token;
          }
        }
      } finally {
        await chat.close();
      }
    } finally {
      _running--;
      if (model != null && _running == 0) {
        _closeWhenIdle(model);
      }
    }
  }
}
