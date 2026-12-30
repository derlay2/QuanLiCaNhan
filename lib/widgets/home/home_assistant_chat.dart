import 'package:flutter/material.dart';

import '../../ai/personal_memory.dart';
import '../../ai/schedule_chat.dart';
import '../../models/task_model.dart';
import '../../services/schedule_action_runner.dart';
import '../../services/undo.dart';
import '../../theme/app_theme.dart';
import '../../utils/expense_options.dart';
import '../hold_to_talk_button.dart';

/// Khung chat của trợ lý, cao hết chỗ được cho. Đặt lịch, dời, hủy và tóm tắt
/// tuần hoặc vài ngày tới. Mọi thay đổi dữ liệu chỉ thực hiện sau khi người dùng bấm "Xác nhận".
class HomeAssistantChat extends StatefulWidget {
  const HomeAssistantChat({
    required this.tasks,
    required this.onChanged,
    this.onClose,
    super.key,
  });

  final List<TaskModel> tasks;
  final Future<void> Function() onChanged;
  final VoidCallback? onClose;

  @override
  State<HomeAssistantChat> createState() => _HomeAssistantChatState();
}

class _ChatLine {
  _ChatLine({
    required this.text,
    this.fromUser = false,
    this.action,
    this.question,
    this.choices = const [],
    this.undo,
  });

  final String text;
  final bool fromUser;
  final ScheduleAction? action;

  /// Câu của người dùng mà dòng này trả lời, để sửa được khi hiểu sai.
  final String? question;

  /// Các lựa chọn để người dùng chỉ ý đúng.
  final List<(String, VoidCallback)> choices;

  /// Cách trả lại việc vừa làm, hiện tới khi có câu tiếp theo.
  final Undo? undo;
  bool resolved = false;
}

class _HomeAssistantChatState extends State<HomeAssistantChat> {
  static const _accent = Color(0xFF176B87);
  static const _suggestions = [
    'Tuần này có gì?',
    'Chiều nay có gì?',
    '3 ngày tới',
    'Việc nào quá hạn?',
    'Thêm Nộp báo cáo mai 17h',
    'Sáng nay cà phê 35k',
  ];

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _lines = <_ChatLine>[
    _ChatLine(
      text:
          'Mình có thể đặt lịch, dời hoặc hủy việc, ghi thu chi, và tóm tắt '
          'tuần này hoặc vài ngày tới. Bạn cứ gõ tự nhiên, hoặc nhấn giữ micro '
          'để nói.',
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
    setState(() => _lines.add(_ChatLine(text: question, fromUser: true)));
    _add(reply, question);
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
    Undo? undo;
    try {
      (message: done, :undo) = await ScheduleActionRunner.run(action);
      await widget.onChanged();
      final question = line.question;
      if (question != null && !ScheduleChat.isCommand(question)) {
        final before = PersonalMemory.lessonOf(
          PersonalMemory.intentHead,
          question,
        );
        undo = undo?.and(
          () => PersonalMemory.putBack(
            PersonalMemory.intentHead,
            question,
            before,
          ),
        );
        await PersonalMemory.learn(
          PersonalMemory.intentHead,
          question,
          action.intent,
          corrected: false,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
    if (!mounted) {
      return;
    }
    setState(() => _lines.add(_ChatLine(text: done, undo: undo)));
    _scrollToEnd();
  }

  Future<void> _undo(Undo undo) async {
    if (_working) {
      return;
    }
    setState(() => _working = true);
    var undone = false;
    try {
      undone = await undo.run();
      await widget.onChanged();
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
    if (mounted && undone) {
      setState(() => _lines.add(_ChatLine(text: 'Đã hoàn tác.')));
      _scrollToEnd();
    }
  }

  static const _intents = {
    'add_task': 'Thêm việc',
    'move_task': 'Dời việc',
    'cancel_task': 'Hủy việc',
    'expense': 'Ghi chi',
    'income': 'Ghi thu',
    'ask': 'Hỏi thông tin',
  };

  /// Người dùng bấm "Bỏ qua" hoặc "Không đúng ý?": hỏi ý đúng để học.
  void _askMeaning(_ChatLine line) {
    final question = line.question;
    final action = line.action;
    final money = action?.money;
    setState(() {
      line.resolved = true;
      _lines.add(
        _ChatLine(
          text: action == null
              ? 'Ý bạn là gì? Mình sẽ nhớ cho lần sau.'
              : 'Đã bỏ qua. Nếu mình hiểu sai, ý bạn là gì?',
          choices: [
            if (money != null)
              ('Đổi nhóm', () => _askCategory(question, money)),
            if (question != null)
              for (final MapEntry(key: intent, value: label)
                  in _intents.entries)
                if (intent != action?.intent)
                  (label, () => _correct(question, intent)),
          ],
        ),
      );
    });
    _scrollToEnd();
  }

  Future<void> _correct(String question, String intent) async {
    await PersonalMemory.learn(
      PersonalMemory.intentHead,
      question,
      intent,
      corrected: true,
    );
    if (!mounted) {
      return;
    }
    final reply = ScheduleChat.reply(
      question,
      widget.tasks,
      correctIntent: intent,
    );
    _add(reply, question);
  }

  void _askCategory(String? question, ParsedExpense money) {
    setState(() {
      _lines.add(
        _ChatLine(
          text: 'Khoản này thuộc nhóm nào?',
          choices: [
            for (final category in categoriesFor(isIncome: money.isIncome))
              if (category.id != money.categoryId)
                (
                  category.label,
                  () => _add(
                    ScheduleChat.moneyReply(
                      ParsedExpense(
                        note: money.note,
                        amount: money.amount,
                        isIncome: money.isIncome,
                        categoryId: category.id,
                        date: money.date,
                      ),
                    ),
                    question,
                  ),
                ),
          ],
        ),
      );
    });
    _scrollToEnd();
  }

  void _add(ScheduleReply reply, String? question) {
    setState(
      () => _lines.add(
        _ChatLine(
          text: reply.text,
          action: reply.action,
          question: question,
          choices: [
            if (question != null)
              for (final intent in reply.choices)
                (_intents[intent]!, () => _correct(question, intent)),
          ],
        ),
      ),
    );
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
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: _accent, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Trợ lý',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              if (widget.onClose case final onClose?)
                IconButton(
                  tooltip: 'Đóng trợ lý',
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.zero,
              itemCount: _lines.length,
              itemBuilder: (context, index) => _bubble(_lines[index]),
            ),
          ),
          const SizedBox(height: 8),
          // Một hàng cuộn ngang, để chỗ cho đoạn chat khi bàn phím mở.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final suggestion in _suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(suggestion),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _send(suggestion),
                    ),
                  ),
              ],
            ),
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
                icon: Icon(Icons.send_rounded, color: AppTheme.accent(context)),
              ),
              HoldToTalkButton(compact: true, onFinished: _send),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bubble(_ChatLine line) {
    final isUser = line.fromUser;
    final action = line.action;
    final isLast = identical(line, _lines.last);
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
                    onPressed: () => _askMeaning(line),
                    child: const Text('Bỏ qua'),
                  ),
                  FilledButton(
                    onPressed: _working ? null : () => _confirm(line),
                    child: const Text('Xác nhận'),
                  ),
                ],
              ),
            ],
            if (action == null &&
                line.question != null &&
                line.choices.isEmpty &&
                isLast)
              TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _askMeaning(line),
                child: const Text('Không đúng ý?'),
              ),
            if (line.undo case final undo? when isLast)
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _working ? null : () => _undo(undo),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('Hoàn tác'),
              ),
            if (line.choices.isNotEmpty && isLast) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (label, onPressed) in line.choices)
                    ActionChip(
                      label: Text(label),
                      visualDensity: VisualDensity.compact,
                      onPressed: onPressed,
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
