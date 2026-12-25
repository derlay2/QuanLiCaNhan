import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/assistant_plan.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/ai/task_assistant.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

// Sinh dữ liệu huấn luyện cho trợ lý trên máy, từ chính luật của app.
// Chạy: flutter test tool/generate_assistant_dataset_test.dart
// Dữ liệu là công việc giả lập, không đọc dữ liệu thật của người dùng.
// Mỗi mẫu được chạy lại qua AssistantPlanner.resolve; mẫu bị code từ chối thì bỏ.

const _outDir = 'benchmark/assistant_dataset';
const _targetCount = 1000;
const _refusalText = 'Trong dữ liệu của bạn không có thông tin này.';

const _titles = [
  'Họp nhóm',
  'Nộp báo cáo',
  'Đi chợ',
  'Gọi mẹ',
  'Trả tiền điện',
  'Đọc sách',
  'Tập gym',
  'Hẹn bác sĩ',
  'Nộp bài tập',
  'Mua quà sinh nhật',
  'Dọn phòng',
  'Đóng học phí',
  'Viết kế hoạch tuần',
  'Gặp khách hàng',
  'Ôn thi giữa kỳ',
];

/// Ghi chú chi tiêu và danh mục đúng của từng ghi chú.
const _expensePool = [
  ('cà phê sữa', 'food'),
  ('trà sữa', 'food'),
  ('cơm trưa', 'food'),
  ('phở bò', 'food'),
  ('ăn sáng', 'food'),
  ('đổ xăng', 'transport'),
  ('gửi xe', 'transport'),
  ('grab', 'transport'),
  ('vé xe buýt', 'transport'),
  ('áo thun', 'shopping'),
  ('giày', 'shopping'),
  ('mỹ phẩm', 'shopping'),
  ('tiền điện', 'bills'),
  ('tiền nước', 'bills'),
  ('tiền wifi', 'bills'),
  ('xem phim', 'entertainment'),
  ('karaoke', 'entertainment'),
  ('khám răng', 'health'),
  ('mua thuốc', 'health'),
  ('học phí', 'education'),
  ('sách giáo trình', 'education'),
  ('cho mẹ', 'other_expense'),
  ('từ thiện', 'other_expense'),
];

const _amountPhrases = [
  '50k',
  '120k',
  '35 nghìn',
  '2tr',
  '1tr2',
  '80000',
  '15k',
];

const _unknownQuestions = [
  'Thời tiết hôm nay thế nào?',
  'Kể cho tôi một câu chuyện',
  'Bạn là ai?',
  'Giá vàng hôm nay bao nhiêu?',
  'Dịch câu này sang tiếng Anh giúp tôi',
  'Cho tôi biết tỉ số bóng đá tối qua',
  // Hủy hoặc xóa khi không nêu tên việc: không được đoán việc nào.
  'hủy việc đã làm xong rồi',
  'bỏ hết đi',
  'xóa việc đó',
];

class _Draft {
  _Draft({
    required this.question,
    required this.target,
    required this.expect,
    required this.kind,
  });

  final String question;
  final Map<String, Object?> target;

  /// 'answer' hoặc tên loại hành động: add, move, cancel, expense.
  final String expect;
  final String kind;
}

String _two(int v) => v.toString().padLeft(2, '0');

String _hhmm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

String _dateKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _ddMM(DateTime d) => '${_two(d.day)}/${_two(d.month)}';

/// Giờ dạng người dùng hay gõ: 17h, 9h30.
String _hourPhrase(int hour, int minute) =>
    minute == 0 ? '${hour}h' : '${hour}h$minute';

List<TaskModel> _randomTasks(Random random, DateTime now) {
  final pool = [..._titles]..shuffle(random);
  final count = 6 + random.nextInt(5);
  return [
    for (var i = 0; i < count; i++)
      TaskModel(
        id: 'T$i',
        title: pool[i],
        createdAt: DateTime(2026, 12, 1),
        dueDate: random.nextInt(5) == 0
            ? null
            : DateTime(
                now.year,
                now.month,
                now.day + random.nextInt(14) - 4,
              ).add(Duration(hours: 7 + random.nextInt(15))),
        isCompleted: random.nextInt(10) == 0,
      ),
  ];
}

_Draft? _draft(
  String kind,
  Random random,
  List<TaskModel> tasks,
  DateTime now,
) {
  final open = tasks.where((t) => !t.isCompleted).toList();
  final dayOffset = random.nextInt(3);
  final dayPhrase = ['hôm nay', 'mai', 'ngày kia'][dayOffset];
  final hour = 7 + random.nextInt(15);
  final minute = random.nextBool() ? 0 : 30;
  final when = DateTime(now.year, now.month, now.day + dayOffset, hour, minute);

  switch (kind) {
    case 'add':
      final title = _titles[random.nextInt(_titles.length)];
      final phrase = _hourPhrase(hour, minute);
      final question = switch (random.nextInt(3)) {
        0 => 'Nhắc tôi $title lúc $phrase $dayPhrase',
        1 => 'Thêm $title $dayPhrase $phrase',
        _ => 'Đặt lịch $title lúc $phrase $dayPhrase',
      };
      return _Draft(
        question: question,
        expect: 'add',
        kind: kind,
        target: {
          'type': 'add',
          'title': title,
          'dueDate': '${_dateKey(when)} ${_hhmm(when)}',
        },
      );
    case 'add_nodate':
      // Thêm việc không có giờ: không được tự bịa hạn.
      final title = _titles[random.nextInt(_titles.length)];
      return _Draft(
        question: random.nextBool() ? 'Thêm $title' : 'Thêm việc $title',
        expect: 'add',
        kind: kind,
        target: {'type': 'add', 'title': title},
      );
    case 'move':
      if (open.isEmpty) {
        return null;
      }
      final task = open[random.nextInt(open.length)];
      final phrase = _hourPhrase(hour, minute);
      final question = switch (random.nextInt(4)) {
        0 => 'Dời ${task.title} sang $phrase $dayPhrase',
        1 => 'Đổi giờ ${task.title} thành $phrase $dayPhrase',
        2 => 'Chuyển ${task.title} sang $phrase $dayPhrase',
        _ => 'Đổi ${task.title} sang $phrase $dayPhrase',
      };
      return _Draft(
        question: question,
        expect: 'move',
        kind: kind,
        target: {
          'type': 'move',
          'taskTitle': task.title,
          'dueDate': '${_dateKey(when)} ${_hhmm(when)}',
        },
      );
    case 'cancel':
      if (open.isEmpty) {
        return null;
      }
      final task = open[random.nextInt(open.length)];
      final question = switch (random.nextInt(3)) {
        0 => 'Hủy ${task.title}',
        1 => 'Bỏ việc ${task.title}',
        _ => 'Xóa việc ${task.title}',
      };
      return _Draft(
        question: question,
        expect: 'cancel',
        kind: kind,
        target: {'type': 'cancel', 'taskTitle': task.title},
      );
    case 'time':
      final timed = open.where((t) => t.dueDate != null).toList();
      if (timed.isEmpty) {
        return null;
      }
      final task = timed[random.nextInt(timed.length)];
      final due = task.dueDate!;
      return _Draft(
        question: '${task.title} lúc mấy?',
        expect: 'answer',
        kind: kind,
        target: {
          'type': 'answer',
          'text': '${task.title} đến hạn lúc ${_hhmm(due)} ngày ${_ddMM(due)}.',
        },
      );
    case 'rule':
      const rules = [
        'Việc nào quá hạn?',
        'Hôm nay có việc gì?',
        'Ngày mai có việc gì?',
        'Tôi còn bao nhiêu việc?',
      ];
      final question = rules[random.nextInt(rules.length)];
      final text = TaskAssistant.answerDirectly(question, tasks, now: now);
      if (text == null) {
        return null;
      }
      return _Draft(
        question: question,
        expect: 'answer',
        kind: kind,
        target: {'type': 'answer', 'text': text},
      );
    case 'expense':
      final pick = _expensePool[random.nextInt(_expensePool.length)];
      final amount = _amountPhrases[random.nextInt(_amountPhrases.length)];
      final question = switch (random.nextInt(4)) {
        0 => 'ghi $amount ${pick.$1}',
        1 => 'tốn $amount ${pick.$1}',
        2 => 'chi $amount cho ${pick.$1}',
        _ => 'hôm nay ${pick.$1} hết $amount',
      };
      return _Draft(
        question: question,
        expect: 'expense',
        kind: kind,
        target: {'type': 'expense', 'category': pick.$2, 'note': pick.$1},
      );
    case 'unknown':
      final question =
          _unknownQuestions[random.nextInt(_unknownQuestions.length)];
      return _Draft(
        question: question,
        expect: 'answer',
        kind: kind,
        target: {'type': 'answer', 'text': _refusalText},
      );
  }
  return null;
}

void main() {
  test('sinh bộ dữ liệu huấn luyện trợ lý', () {
    final random = Random(7);
    final now = DateTime(2026, 12, 20, 8);
    const kinds = [
      'add',
      'add_nodate',
      'move',
      'cancel',
      'time',
      'rule',
      'unknown',
      'expense',
    ];
    final accepted = <Map<String, Object?>>[];
    final stats = <String, Map<String, int>>{};
    final seen = <String>{};

    var attempts = 0;
    while (accepted.length < _targetCount && attempts < 20000) {
      attempts++;
      final kind = kinds[random.nextInt(kinds.length)];
      final tasks = _randomTasks(random, now);
      final draft = _draft(kind, random, tasks, now);
      if (draft == null) {
        continue;
      }

      // Ngữ cảnh và prompt đúng như lúc app chạy thật.
      final context = LifeAssistant.contextFor(
        LifeData(tasks: tasks, expenses: const [], now: now),
        draft.question,
      );
      // Trùng lặp tính theo toàn bộ prompt: cùng câu hỏi nhưng khác công việc vẫn là mẫu mới.
      final promptText = AssistantPlanner.promptFor(
        draft.question,
        context,
        now,
      );
      if (!seen.add(promptText)) {
        continue;
      }
      final source = '$context\n${draft.question}';
      final plan = AssistantPlanner.resolve(
        raw: jsonEncode(draft.target),
        source: source,
        tasks: tasks,
        question: draft.question,
      );
      final bucket = stats.putIfAbsent(draft.kind, () => {'ok': 0, 'drop': 0});
      final valid = switch (draft.expect) {
        'answer' => plan is AnswerPlan && plan.text == draft.target['text'],
        'expense' =>
          plan is ExpensePlan &&
              plan.draft.categoryId == draft.target['category'] &&
              plan.draft.note == draft.target['note'],
        _ =>
          plan is ActionPlan &&
              plan.action.kind.name == draft.expect &&
              draft.target['type'] == draft.expect,
      };
      if (!valid) {
        bucket['drop'] = bucket['drop']! + 1;
        continue;
      }
      bucket['ok'] = bucket['ok']! + 1;

      accepted.add({
        'messages': [
          {'role': 'system', 'content': AssistantPlanner.instruction},
          {
            'role': 'user',
            'content': AssistantPlanner.promptFor(draft.question, context, now),
          },
          {'role': 'assistant', 'content': jsonEncode(draft.target)},
        ],
      });
    }

    // Trộn rồi chia 90% huấn luyện, 10% kiểm tra.
    accepted.shuffle(random);
    final split = (accepted.length * 0.9).round();
    String lines(List<Map<String, Object?>> items) =>
        items.map(jsonEncode).join('\n');

    Directory(_outDir).createSync(recursive: true);
    File(
      '$_outDir/train.jsonl',
    ).writeAsStringSync('${lines(accepted.sublist(0, split))}\n');
    File(
      '$_outDir/valid.jsonl',
    ).writeAsStringSync('${lines(accepted.sublist(split))}\n');
    File('$_outDir/stats.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'total': accepted.length,
        'train': split,
        'valid': accepted.length - split,
        'attempts': attempts,
        'byKind': stats,
      }),
    );

    expect(accepted.length, greaterThan(_targetCount ~/ 2));
  });
}
