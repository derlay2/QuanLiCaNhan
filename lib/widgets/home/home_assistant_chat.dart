import 'package:flutter/material.dart';

import '../../ai/schedule_chat.dart';
import '../../database/local_db.dart';
import '../../models/task_model.dart';
import '../../theme/app_theme.dart';
import '../hold_to_talk_button.dart';

/// Khung chat trên màn hình chính. Đặt lịch, dời, hủy và tóm tắt tuần hoặc vài
/// ngày tới. Mọi thay đổi dữ liệu chỉ thực hiện sau khi người dùng bấm "Xác nhận".
class HomeAssistantChat extends StatefulWidget {
  const HomeAssistantChat({
    required this.tasks,
    required this.onChanged,
    super.key,
  });

  final List<TaskModel> tasks;
  final Future<void> Function() onChanged;

  @override
  State<HomeAssistantChat> createState() => _HomeAssistantChatState();
}

class _ChatLine {
  _ChatLine({required this.text, this.fromUser = false, this.action});

  final String text;
  final bool fromUser;
  final ScheduleAction? action;
  bool resolved = false;
}

class _HomeAssistantChatState extends State<HomeAssistantChat> {
  static const _accent = Color(0xFF176B87);
  static const _suggestions = [
    'Tuần này có gì?',
    '3 ngày tới',
    'Việc nào quá hạn?',
    'Thêm Nộp báo cáo mai 17h',
  ];

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _lines = <_ChatLine>[
    _ChatLine(
      text:
          'Mình có thể đặt lịch, dời hoặc hủy việc, và tóm tắt tuần này hoặc '
          'vài ngày tới. Bạn gõ hoặc nhấn giữ micro để nói.',
    ),
  ];
  bool _working = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    final question = text.trim();
    if (question.isEmpty) {
      return;
    }
    _input.clear();
    final reply = ScheduleChat.reply(question, widget.tasks);
    setState(() {
      _lines.add(_ChatLine(text: question, fromUser: true));
      _lines.add(_ChatLine(text: reply.text, action: reply.action));
    });
    _scrollToEnd();
  }

  Future<void> _confirm(_ChatLine line) async {
    final action = line.action;
    if (action == null || _working) {
      return;
    }
    setState(() {
      line.resolved = true;
      _working = true;
    });

    final String done;
    try {
      switch (action.kind) {
        case ScheduleActionKind.add:
          await LocalDb.createTask(
            title: action.title,
            dueDate: action.dueDate,
            endAt: action.endAt,
            categoryId: action.categoryId ?? 'work',
          );
          done = 'Đã thêm "${action.title}".';
        case ScheduleActionKind.move:
          await LocalDb.updateTask(
            id: action.taskId!,
            dueDate: action.dueDate,
            endAt: action.endAt,
          );
          done = 'Đã dời "${action.title}".';
        case ScheduleActionKind.cancel:
          await LocalDb.deleteTask(action.taskId!);
          done = 'Đã hủy "${action.title}".';
      }
      await widget.onChanged();
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
    if (!mounted) {
      return;
    }
    setState(() => _lines.add(_ChatLine(text: done)));
    _scrollToEnd();
  }

  void _dismiss(_ChatLine line) {
    setState(() {
      line.resolved = true;
      _lines.add(_ChatLine(text: 'Đã bỏ qua.'));
    });
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: _accent, size: 20),
                SizedBox(width: 8),
                Text(
                  'Trợ lý',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: true,
                itemCount: _lines.length,
                itemBuilder: (context, index) => _bubble(_lines[index]),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final suggestion in _suggestions)
                  ActionChip(
                    label: Text(suggestion),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _send(suggestion),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Hỏi hoặc ra lệnh cho trợ lý',
                      filled: true,
                      fillColor: AppTheme.inputFill(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Gửi',
                  onPressed: () => _send(_input.text),
                  icon: Icon(
                    Icons.send_rounded,
                    color: AppTheme.accent(context),
                  ),
                ),
                HoldToTalkButton(compact: true, onFinished: _send),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(_ChatLine line) {
    final isUser = line.fromUser;
    final action = line.action;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: isUser
              ? AppTheme.accent(context)
              : AppTheme.bubbleFill(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              line.text,
              style: TextStyle(
                color: isUser
                    ? AppTheme.onAccent(context)
                    : AppTheme.ink(context),
                height: 1.35,
              ),
            ),
            if (action != null && !line.resolved) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => _dismiss(line),
                    child: const Text('Bỏ qua'),
                  ),
                  FilledButton(
                    onPressed: _working ? null : () => _confirm(line),
                    child: const Text('Xác nhận'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
