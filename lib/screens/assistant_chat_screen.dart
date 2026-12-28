import 'package:flutter/material.dart';

import '../ai/assistant_plan.dart';
import '../ai/life_assistant.dart';
import '../ai/schedule_chat.dart';
import '../database/expense_db.dart';
import '../models/task_model.dart';
import '../services/local_assistant_llm.dart';
import '../services/schedule_action_runner.dart';
import '../services/undo.dart';
import '../utils/app_log.dart';
import '../utils/expense_options.dart';
import '../widgets/model_download_dialog.dart';

/// Hỏi đáp về công việc. Câu hỏi cố định được trả lời bằng luật; các câu khác
/// do trợ lý trên máy trả lời. Model trả JSON, code kiểm tra trước khi hiển thị.
/// Mọi thay đổi dữ liệu chỉ thực hiện sau khi người dùng bấm "Xác nhận".
class AssistantChatScreen extends StatefulWidget {
  const AssistantChatScreen({required this.tasks, super.key});

  final List<TaskModel> tasks;

  @override
  State<AssistantChatScreen> createState() => _AssistantChatScreenState();
}

class _ChatMessage {
  _ChatMessage({required this.text, required this.fromUser, this.undo});

  String text;
  final bool fromUser;
  ScheduleAction? action;
  ExpenseDraft? expense;

  /// Cách trả lại việc vừa làm, hiện tới khi có câu tiếp theo.
  final Undo? undo;
  bool resolved = false;

  bool get hasAction => action != null || expense != null;
}

class _AssistantChatScreenState extends State<AssistantChatScreen> {
  static const _accent = Color(0xFF176B87);
  static const _examples = [
    'Việc nào quá hạn?',
    'Hôm nay có việc gì?',
    'Ngày mai có việc gì?',
    'Nên làm gì trước?',
    'Nhắc tôi nộp báo cáo lúc 17h mai',
    'Tháng này tôi đã chi bao nhiêu?',
    'Ngân sách còn lại bao nhiêu?',
    'BMI của tôi là bao nhiêu?',
    'Hôm nay tôi tập gì?',
  ];

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <_ChatMessage>[];
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final question = (preset ?? _input.text).trim();
    if (question.isEmpty || _busy) {
      return;
    }
    _input.clear();

    final data = LifeData.load(widget.tasks);
    final direct = LifeAssistant.answerDirectly(question, data);
    final reply = _ChatMessage(text: direct ?? '', fromUser: false);
    setState(() {
      _messages.add(_ChatMessage(text: question, fromUser: true));
      _messages.add(reply);
      _busy = direct == null;
    });
    _scrollToEnd();

    if (direct != null) {
      return;
    }

    try {
      if (!await confirmModelDownload(context)) {
        if (mounted) {
          setState(
            () => reply.text =
                'Câu này cần trợ lý trên máy, hiện chưa được tải. Bạn vẫn có '
                'thể hỏi: “việc quá hạn”, “hôm nay có việc gì”, “nên làm gì '
                'trước”.',
          );
        }
        return;
      }
      final prompt = LifeAssistant.contextFor(data, question);
      final raw = await LocalAssistantLlm.replyAll(
        AssistantPlanner.promptFor(question, prompt, data.now),
        instruction: AssistantPlanner.instruction,
      );
      if (!mounted) {
        return;
      }
      final plan = AssistantPlanner.resolve(
        raw: raw,
        source: '$prompt\n$question',
        tasks: widget.tasks,
        question: question,
      );
      setState(() {
        reply.text = plan.text;
        reply.action = plan is ActionPlan ? plan.action : null;
        reply.expense = plan is ExpensePlan ? plan.draft : null;
      });
      _scrollToEnd();
    } catch (error, stackTrace) {
      AppLog.error('assistant_chat_screen', error, stackTrace);
      if (mounted) {
        setState(() {
          reply.text =
              'Trợ lý trên máy không chạy được. Bạn vẫn có thể hỏi: '
              '“việc quá hạn”, “hôm nay có việc gì”, “nên làm gì trước”.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _confirm(_ChatMessage message) async {
    final action = message.action;
    final expense = message.expense;
    if ((action == null && expense == null) || message.resolved || _busy) {
      return;
    }
    setState(() {
      message.resolved = true;
      _busy = true;
    });

    var done = '';
    Undo? undo;
    try {
      if (expense != null) {
        final added = await ExpenseDb.add(
          amount: expense.amount,
          isIncome: false,
          categoryId: expense.categoryId,
          date: expense.date,
          note: expense.note,
        );
        done = 'Đã ghi chi tiêu ${formatMoney(expense.amount)}.';
        undo = Undo.addedExpense(added.id);
      } else {
        (message: done, :undo) = await ScheduleActionRunner.run(action!);
      }
    } catch (error, stackTrace) {
      AppLog.error('assistant_chat_screen', error, stackTrace);
      done = 'Không thực hiện được. Hãy thử lại sau.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _messages.add(_ChatMessage(text: done, fromUser: false, undo: undo));
        });
        _scrollToEnd();
      }
    }
  }

  Future<void> _undo(Undo undo) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    var done = '';
    try {
      if (await undo.run()) {
        done = 'Đã hoàn tác.';
      }
    } catch (error, stackTrace) {
      AppLog.error('assistant_chat_screen', error, stackTrace);
      done = 'Không hoàn tác được. Hãy thử lại sau.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (done.isNotEmpty) {
            _messages.add(_ChatMessage(text: done, fromUser: false));
          }
        });
        _scrollToEnd();
      }
    }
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
    return Scaffold(
      appBar: AppBar(title: const Text('Hỏi trợ lý')),
      body: Column(
        children: [
          ValueListenableBuilder<int?>(
            valueListenable: LocalAssistantLlm.downloadProgress,
            builder: (context, progress, _) {
              if (progress == null) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Đang tải trợ lý trên máy: $progress%'),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: progress / 100),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: _messages.isEmpty
                ? _EmptyHint(examples: _examples, onTap: _send)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      return _Bubble(
                        message: message,
                        accent: _accent,
                        waiting:
                            _busy &&
                            !message.fromUser &&
                            index == _messages.length - 1 &&
                            message.text.isEmpty,
                        onConfirm: () => _confirm(message),
                        onUndo:
                            message.undo == null ||
                                index != _messages.length - 1
                            ? null
                            : () => _undo(message.undo!),
                        onDismiss: () => setState(() {
                          message.resolved = true;
                          _messages.add(
                            _ChatMessage(text: 'Đã bỏ qua.', fromUser: false),
                          );
                        }),
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !_busy,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: 'Hỏi về công việc, chi tiêu, sức khỏe…',
                      filled: true,
                      fillColor: const Color(0xFFF5F7F8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Gửi',
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Trợ lý trên máy có thể sai. Hãy đối chiếu với dữ liệu của bạn.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.examples, required this.onTap});

  final List<String> examples;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Hỏi về công việc, chi tiêu hoặc sức khỏe. Thử một trong các câu sau:',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final example in examples)
              ActionChip(label: Text(example), onPressed: () => onTap(example)),
          ],
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.accent,
    required this.waiting,
    required this.onConfirm,
    required this.onUndo,
    required this.onDismiss,
  });

  final _ChatMessage message;
  final Color accent;
  final bool waiting;
  final VoidCallback onConfirm;
  final VoidCallback? onUndo;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isUser = message.fromUser;
    final showActions = message.hasAction && !message.resolved;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        decoration: BoxDecoration(
          color: isUser ? accent : const Color(0xFFF0F3F5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: waiting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SelectableText(
                    message.text,
                    style: TextStyle(
                      color: isUser ? Colors.white : Colors.black87,
                      height: 1.4,
                    ),
                  ),
                  if (onUndo != null)
                    TextButton.icon(
                      onPressed: onUndo,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('Hoàn tác'),
                    ),
                  if (showActions)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: onDismiss,
                          child: const Text('Bỏ qua'),
                        ),
                        FilledButton(
                          onPressed: onConfirm,
                          child: const Text('Xác nhận'),
                        ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}
