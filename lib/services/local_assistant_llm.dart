import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_llama/flutter_edge_ai_llama.dart';
import 'package:path_provider/path_provider.dart';

import '../ai/life_assistant.dart';
import '../ai/llm_guard.dart';
import '../ai/task_advisor.dart';
import '../models/task_model.dart';

/// Trợ lý AI chạy hoàn toàn trên máy (GGUF qua llama.cpp), không gọi API ngoài.
///
/// Model Qwen2.5 1.5B (~1.1 GB, Q4_K_M) chỉ tải một lần khi dùng lần đầu, sau đó chạy offline.
class LocalAssistantLlm {
  static const modelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/'
      'qwen2.5-1.5b-instruct-q4_k_m.gguf';

  static const modelId = 'qwen2.5-1.5b-instruct-q4_k_m';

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

  static Future<void> _ensureInstalled() async {
    await _initialize();
    final localPath = await _localModelPath();
    // Gọi install để đặt model này làm active; model đã có sẵn thì không tải lại.
    // Ưu tiên file tự huấn luyện trên máy; nếu không có thì tải model gốc từ mạng.
    try {
      final builder = FlutterEdgeAi.installModel(
        modelType: ModelType.general,
        fileType: ModelFileType.gguf,
      );
      final source = localPath != null
          ? builder.fromFile(localPath)
          : builder.fromNetwork(modelUrl);
      await source.withProgress((percent) {
        downloadProgress.value = percent;
      }).install();
    } finally {
      downloadProgress.value = null;
    }
  }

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
  static Future<String> replyAll(String prompt, {String? instruction}) async {
    final buffer = StringBuffer();
    await for (final token in reply(prompt, instruction: instruction)) {
      buffer.write(token);
    }
    return buffer.toString();
  }

  /// Trả lời [prompt] theo từng token. Mỗi lần gọi nạp model, nên gọi ít lần.
  static Stream<String> reply(String prompt, {String? instruction}) async* {
    await _ensureInstalled();
    final model = await FlutterEdgeAi.getActiveModel(maxTokens: 2048);
    try {
      final chat = await model.openChat(
        systemInstruction: instruction ?? systemInstruction,
        maxOutputTokens: 160,
      );
      await chat.addQuery(Message.text(text: prompt, isUser: true));
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) {
          yield response.token;
        }
      }
    } finally {
      await model.close();
    }
  }
}
