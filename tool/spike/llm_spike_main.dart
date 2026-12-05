import 'package:flutter/material.dart';

import 'package:quan_ly_ca_nhan/ai/task_advisor.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/local_assistant_llm.dart';

/// Bản thử riêng để kiểm tra LLM chạy trên máy, không dùng Firebase.
/// Chạy: flutter run -t tool/spike/llm_spike_main.dart
void main() {
  runApp(const MaterialApp(home: LlmSpikeScreen()));
}

class LlmSpikeScreen extends StatefulWidget {
  const LlmSpikeScreen({super.key});

  @override
  State<LlmSpikeScreen> createState() => _LlmSpikeScreenState();
}

class _LlmSpikeScreenState extends State<LlmSpikeScreen> {
  final _controller = TextEditingController(
    text:
        'Công việc hiện có:\n'
        '- Họp nhóm (hạn: 31/10 09:00, ưu tiên cao)\n'
        '- Nộp báo cáo (hạn: 31/10 17:00, ưu tiên cao)\n'
        '- Mua đồ (không có hạn, ưu tiên thấp)\n'
        'Câu hỏi: Nên làm việc nào trước?',
  );
  String _rule = '';
  String _output = '';
  String _status = 'Nhấn "Hỏi" để thử';
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Công việc mẫu có hạn tương đối so với bây giờ, để thứ tự luôn có ý nghĩa.
  List<TaskModel> _sampleTasks() {
    final now = DateTime.now();
    return [
      TaskModel(id: '1', title: 'Mua đồ', createdAt: now, priorityLevel: 0),
      TaskModel(
        id: '2',
        title: 'Họp nhóm',
        createdAt: now,
        dueDate: now.add(const Duration(hours: 2)),
        priorityLevel: 2,
      ),
      TaskModel(
        id: '3',
        title: 'Nộp báo cáo',
        createdAt: now,
        dueDate: now.add(const Duration(hours: 6)),
        priorityLevel: 2,
      ),
      TaskModel(
        id: '4',
        title: 'Trả tiền điện',
        createdAt: now,
        dueDate: now.subtract(const Duration(hours: 1)),
        priorityLevel: 1,
      ),
    ];
  }

  Future<void> _ask() async {
    final ranked = TaskAdvisor.rank(_sampleTasks());
    setState(() {
      _busy = true;
      _output = '';
      _rule = TaskAdvisor.plainAdvice(ranked);
      _status = 'Đang tải/nạp model...';
    });
    final watch = Stopwatch()..start();
    int? firstTokenMs;
    try {
      await for (final token in LocalAssistantLlm.adviseTasks(_sampleTasks())) {
        firstTokenMs ??= watch.elapsedMilliseconds;
        setState(() => _output += token);
      }
      setState(
        () => _status =
            'Xong trong ${watch.elapsedMilliseconds} ms (token đầu: ${firstTokenMs ?? '-'} ms)',
      );
    } catch (e) {
      setState(() => _status = 'Lỗi: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thử LLM trên máy')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              maxLines: 3,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _ask,
              child: const Text('Hỏi'),
            ),
            const SizedBox(height: 12),
            Text(_status),
            const SizedBox(height: 12),
            Text(_rule),
            const SizedBox(height: 12),
            Expanded(child: SingleChildScrollView(child: Text(_output))),
          ],
        ),
      ),
    );
  }
}
