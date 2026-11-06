import 'package:flutter/material.dart';

import '../ai/habit_engine.dart';
import '../ai/task_advisor.dart';
import '../models/task_model.dart';
import '../services/local_assistant_llm.dart';
import '../services/settings_service.dart';
import '../services/vietnamese_tts.dart';
import '../widgets/email_summary_panel.dart';
import '../widgets/suggestion_panel.dart';

/// Thứ tự công việc do luật của app tính; trợ lý trên máy (nếu chạy được)
/// chỉ giải thích thêm. Có thể đọc toàn bộ gợi ý bằng giọng nói.
class TaskAdvisorScreen extends StatefulWidget {
  const TaskAdvisorScreen({required this.tasks, super.key});

  final List<TaskModel> tasks;

  @override
  State<TaskAdvisorScreen> createState() => _TaskAdvisorScreenState();
}

class _TaskAdvisorScreenState extends State<TaskAdvisorScreen> {
  static const _accent = Color(0xFF176B87);

  final _tts = VietnameseTts();
  late final List<TaskModel> _ranked = TaskAdvisor.rank(widget.tasks);
  late final _suggestions = HabitEngine.taskSuggestions(
    HabitInput(
      now: DateTime.now(),
      tasks: widget.tasks,
      reminderMinutes: SettingsService.reminderMinutes,
    ),
  );
  String _explanation = '';
  String _status = '';
  bool _busy = false;

  @override
  void dispose() {
    _tts.dispose();
    super.dispose();
  }

  Future<void> _askExplanation() async {
    setState(() {
      _busy = true;
      _explanation = '';
      _status = 'Đang nạp trợ lý trên máy. Lần đầu cần tải khoảng 490 MB.';
    });
    try {
      var first = true;
      await for (final token in LocalAssistantLlm.adviseTasks(widget.tasks)) {
        if (first) {
          first = false;
          setState(() => _status = '');
        }
        setState(() => _explanation += token);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _status =
            'Không chạy được trợ lý trên máy này. Thứ tự bên trên vẫn đúng.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _speak() async {
    final text = [
      TaskAdvisor.spokenAdvice(_ranked),
      if (_explanation.isNotEmpty) _explanation,
    ].join(' ');
    final ok = await _tts.speak(text);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Máy chưa có giọng tiếng Việt để đọc'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trợ lý công việc'),
        actions: [
          IconButton(
            tooltip: 'Đọc gợi ý',
            onPressed: _speak,
            icon: const Icon(Icons.volume_up_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_ranked.isEmpty)
            const Text('Bạn không có công việc nào đang chờ.')
          else ...[
            const Text(
              'Nên làm theo thứ tự',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _ranked.length; i++)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _accent.withValues(alpha: 0.12),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(color: _accent),
                    ),
                  ),
                  title: Text(_ranked[i].title),
                  subtitle: Text(TaskAdvisor.detail(_ranked[i])),
                ),
              ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy || _ranked.isEmpty ? null : _askExplanation,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: Text(_busy ? 'Đang giải thích...' : 'Hỏi trợ lý giải thích'),
          ),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_status),
          ],
          if (_explanation.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(_explanation, style: const TextStyle(height: 1.4)),
          ],
          if (_suggestions.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionTitle('Gợi ý'),
            SuggestionPanel(suggestions: _suggestions),
          ],
          const SizedBox(height: 24),
          const _SectionTitle('Gmail'),
          const EmailSummaryPanel(),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    );
  }
}
