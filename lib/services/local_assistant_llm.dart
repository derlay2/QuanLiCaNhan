import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_llama/flutter_edge_ai_llama.dart';

import '../ai/task_advisor.dart';
import '../models/task_model.dart';

/// Trợ lý AI chạy hoàn toàn trên máy (GGUF qua llama.cpp), không gọi API ngoài.
///
/// Model (~490 MB) chỉ tải một lần khi dùng lần đầu, sau đó chạy offline.
class LocalAssistantLlm {
  static const modelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/'
      'qwen2.5-0.5b-instruct-q4_k_m.gguf';

  static const modelId = 'qwen2.5-0.5b-instruct-q4_k_m';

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

  static Future<void> _ensureInstalled() async {
    await _initialize();
    // Gọi install để đặt model này làm active; model đã có sẵn thì không tải lại.
    await FlutterEdgeAi.installModel(
      modelType: ModelType.general,
      fileType: ModelFileType.gguf,
    ).fromNetwork(modelUrl).install();
  }

  /// Giải thích thứ tự công việc đã được [TaskAdvisor] tính sẵn.
  static Stream<String> adviseTasks(List<TaskModel> tasks) {
    return reply(TaskAdvisor.promptFor(TaskAdvisor.rank(tasks)));
  }

  /// Chỉ dẫn cho việc tóm tắt thông báo Gmail: chỉ dựa trên nội dung đã cho.
  static const emailInstruction =
      'Bạn tóm tắt thông báo email cho người dùng. Chỉ trả lời bằng tiếng Việt. '
      'Chỉ dựa trên nội dung được cung cấp, không bịa thêm. '
      'Trả lời tối đa 4 gạch đầu dòng, ngắn gọn.';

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
