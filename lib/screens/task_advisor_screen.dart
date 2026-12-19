import 'package:flutter/material.dart';

import '../ai/habit_engine.dart';
import '../ai/task_advisor.dart';
import '../models/task_model.dart';
import 'assistant_chat_screen.dart';
import '../services/settings_service.dart';
import '../services/vietnamese_tts.dart';
import '../services/gmail_notification_service.dart';
import '../widgets/email_summary_panel.dart';
import '../widgets/suggestion_panel.dart';

/// Thứ tự và lý do do luật của app tạo ra, không dùng model nên không bịa.
/// Có thể đọc toàn bộ gợi ý bằng giọng nói.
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
  late final String _explanation = TaskAdvisor.explain(_ranked);

  @override
  void dispose() {
    _tts.dispose();
    super.dispose();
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
          const SnackBar(content: Text('Máy chưa có giọng tiếng Việt để đọc')),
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
            tooltip: 'Hỏi trợ lý',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AssistantChatScreen(tasks: widget.tasks),
              ),
            ),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
          ),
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
          if (_ranked.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionTitle('Lý do'),
            const SizedBox(height: 8),
            Text(_explanation, style: const TextStyle(height: 1.4)),
          ],
          if (_suggestions.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionTitle('Gợi ý'),
            SuggestionPanel(suggestions: _suggestions),
          ],
          if (GmailNotificationService.isSupported) ...[
            const SizedBox(height: 24),
            const _SectionTitle('Gmail'),
            const EmailSummaryPanel(),
          ],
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
