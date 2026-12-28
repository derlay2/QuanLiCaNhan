import 'package:flutter/material.dart';

import '../ai/category_learner.dart';
import '../ai/late_risk.dart';
import '../ai/personal_head.dart';
import '../ai/personal_memory.dart';
import '../ai/routine_engine.dart';
import '../ai/task_money.dart';
import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../services/undo.dart';
import '../utils/expense_options.dart';
import '../utils/task_options.dart';
import '../widgets/undo_bar.dart';

/// Cho người dùng thấy app đã học gì từ họ, và xóa điều học sai.
class LearnedScreen extends StatefulWidget {
  const LearnedScreen({super.key});

  @override
  State<LearnedScreen> createState() => _LearnedScreenState();
}

class _LearnedScreenState extends State<LearnedScreen> {
  static const _intentLabels = {
    'add_task': 'Thêm việc',
    'move_task': 'Dời việc',
    'cancel_task': 'Hủy việc',
    'ask': 'Hỏi thông tin',
    'expense': 'Ghi chi',
    'income': 'Ghi thu',
    'other': 'Chuyện khác',
  };
  static const _maxWords = 20;

  late List<Lesson> _sentences;
  late List<Lesson> _titles;
  late List<Lesson> _noMoney;
  late SelfCheck? _check;
  late bool _usesHead;
  late int _sentenceCount;
  late List<LearnedWord> _words;
  late ({int correct, int tested}) _accuracy;
  late List<Routine> _routines;
  late LateRiskModel? _late;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final now = DateTime.now();
    final tasks = LocalDb.getTasksSnapshot();
    final expenses = ExpenseDb.getAll();
    final sentences = PersonalMemory.lessons(PersonalMemory.intentHead);
    List<Lesson> corrected(List<Lesson> all) => [
      for (final lesson in all.reversed)
        if (lesson.corrected) lesson,
    ];
    _sentenceCount = sentences.length;
    _sentences = corrected(sentences);
    _titles = corrected(PersonalMemory.lessons(PersonalMemory.taskHead));
    _noMoney = TaskMoney.silenced();
    _check = Personalizer.intentCheck();
    _usesHead = Personalizer.usesIntentHead;
    _words = CategoryLearner.learnedWords(expenses);
    _accuracy = CategoryLearner.accuracy(expenses);
    _routines = RoutineEngine.learn(tasks, now);
    _late = LateRiskModel.train(tasks, now);
  }

  Future<void> _forget(Future<void> Function() action, Undo undo) async {
    await action();
    if (!mounted) {
      return;
    }
    setState(_load);
    showUndo(
      ScaffoldMessenger.of(context),
      'App đã quên điều này',
      undo,
      onUndone: () {
        if (mounted) {
          setState(_load);
        }
      },
    );
  }

  Future<void> _forgetLesson(String head, Lesson lesson) => _forget(
    () => PersonalMemory.removeLesson(head, lesson),
    Undo(() => PersonalMemory.putBack(head, lesson.text, lesson)),
  );

  Future<void> _forgetTopics(List<String> topics) {
    // Chủ đề có thể đã bị quên một lần trước đó, phải trả lại đúng mốc cũ.
    final before = {
      for (final topic in topics) topic: PersonalMemory.forgottenAt(topic),
    };
    return _forget(
      () async {
        for (final topic in topics) {
          await PersonalMemory.forget(topic);
        }
      },
      Undo(() async {
        for (final MapEntry(key: topic, value: at) in before.entries) {
          await (at == null
              ? PersonalMemory.remember(topic)
              : PersonalMemory.forget(topic, now: at));
        }
      }),
    );
  }

  Future<void> _confirmForgetLate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Học lại từ đầu?'),
        content: const Text(
          'App sẽ quên thói quen trễ hạn và học lại từ các việc tạo sau lúc '
          'này. Công việc của bạn vẫn còn nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Học lại'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _forgetTopics([PersonalMemory.lateTopic]);
    }
  }

  String get _assistantStatus {
    final check = _check;
    if (check == null) {
      return 'Đã có $_sentenceCount/${PersonalHead.minSamples} câu bạn sửa hoặc '
          'xác nhận. Đủ số câu này app mới học cách nói riêng của bạn. Câu đã '
          'sửa thì được nhớ ngay.';
    }
    final result =
        'Trên ${check.tested} câu gần nhất: bản riêng đúng ${check.mine}, bản '
        'có sẵn đúng ${check.before}.';
    return _usesHead
        ? '$result App đang dùng bản riêng của bạn.'
        : '$result Bản riêng chưa tốt hơn nên app vẫn dùng bản có sẵn.';
  }

  @override
  Widget build(BuildContext context) {
    final late = _late;
    return Scaffold(
      appBar: AppBar(title: const Text('App đã học gì về bạn')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Mọi điều dưới đây được học ngay trên máy này và không gửi đi đâu. '
            'Bấm dấu × để app quên điều học sai; công việc và thu chi của bạn '
            'không bị xóa.',
          ),
          _section('Cách bạn nói với trợ lý', _assistantStatus, [
            for (final lesson in _sentences)
              _item(
                '"${lesson.text}"',
                _intentLabels[lesson.label] ?? lesson.label,
                () => _forgetLesson(PersonalMemory.intentHead, lesson),
              ),
          ]),
          _section(
            'Ghi chú thu chi',
            _accuracy.tested == 0
                ? 'Chưa có khoản chi nào có ghi chú.'
                : 'Đoán lại ${_accuracy.tested} khoản chi gần nhất: đúng nhóm '
                      '${_accuracy.correct}.'
                      '${_words.length > _maxWords ? ' Hiện $_maxWords từ gặp nhiều nhất.' : ''}',
            [
              for (final word in _words.take(_maxWords))
                _item(
                  word.display,
                  '${expenseCategoryFor(word.categoryId).label} · '
                  '${word.count}/${word.total} khoản',
                  () => _forgetTopics([
                    for (final part in word.words)
                      PersonalMemory.wordTopic(part),
                  ]),
                ),
            ],
          ),
          _section(
            'Danh mục công việc bạn đã sửa',
            _titles.isEmpty
                ? 'Khi bạn đổi danh mục app tự chọn, app sẽ nhớ ở đây.'
                : null,
            [
              for (final lesson in _titles)
                _item(
                  '"${lesson.text}"',
                  categoryFor(lesson.label).label,
                  () => _forgetLesson(PersonalMemory.taskHead, lesson),
                ),
            ],
          ),
          _section(
            'Việc app thôi hỏi ghi tiền',
            _noMoney.isEmpty
                ? 'Khi bạn chọn "Không ghi" ${TaskMoney.maxSkips} lần với một '
                      'kiểu việc, app sẽ thôi hỏi và ghi lại ở đây.'
                : 'Bấm × để app hỏi lại.',
            [
              for (final lesson in _noMoney)
                _item(
                  '"${lesson.text}"',
                  'Đã bỏ qua ${lesson.label} lần',
                  () => _forgetLesson(PersonalMemory.moneyHead, lesson),
                ),
            ],
          ),
          _section(
            'Khung giờ quen',
            _routines.isEmpty
                ? 'Chưa thấy việc nào lặp lại cùng khung giờ từ '
                      '${RoutineEngine.minOccurrences} ngày.'
                : null,
            [
              for (final routine in _routines)
                _item(
                  routine.title,
                  '${routine.timeLabel} ${routine.cadenceLabel} · '
                  '${routine.occurrences} lần',
                  () => _forgetTopics([
                    PersonalMemory.routineTopic(
                      RoutineEngine.normalize(routine.title),
                    ),
                  ]),
                ),
            ],
          ),
          _section(
            'Kiểu việc bạn hay trễ',
            late == null
                ? 'Chưa đủ dữ liệu, hoặc chưa thấy quy luật rõ. App cần ít nhất '
                      '${LateRiskModel.minSamples} việc đã qua hạn.'
                : 'Tự kiểm tra trên ${late.check.tested} việc gần nhất: đoán '
                      'đúng ${late.check.correct}.',
            [
              if (late != null) ...[
                for (final pattern in late.patterns)
                  ListTile(dense: true, title: Text(pattern)),
                ListTile(
                  leading: const Icon(Icons.restart_alt_rounded),
                  title: const Text('Học lại từ đầu'),
                  onTap: _confirmForgetLate,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _section(String title, String? status, List<Widget> items) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        if (status != null) ...[const SizedBox(height: 6), Text(status)],
        if (items.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: Column(children: items),
          ),
        ],
      ],
    ),
  );

  Widget _item(String title, String subtitle, Future<void> Function() forget) =>
      ListTile(
        dense: true,
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: IconButton(
          tooltip: 'Quên',
          icon: const Icon(Icons.close_rounded),
          onPressed: forget,
        ),
      );
}
