import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quan_ly_ca_nhan/ai/assistant_plan.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/local_assistant_llm.dart';

// Đánh giá model trên máy (emulator). Chạy:
//   flutter test integration_test/assistant_eval_test.dart -d emulator-5554
// Kết quả: log có dòng "EVAL {...}" và file qwen-eval.jsonl trong thư mục ngoài của app.

final _now = DateTime(2026, 12, 20, 8);

TaskModel _t(String id, String title, DateTime? due, {bool done = false}) =>
    TaskModel(
      id: id,
      title: title,
      createdAt: DateTime(2026, 12, 1),
      dueDate: due,
      isCompleted: done,
    );

// Cùng danh sách việc với bộ 30 câu, để đáp án dùng chung một dữ liệu.
final _tasks = [
  _t('1', 'Họp nhóm', DateTime(2026, 12, 21, 10)),
  _t('2', 'Nộp báo cáo', DateTime(2026, 12, 21, 17)),
  _t('3', 'Đi chợ', DateTime(2026, 12, 20, 18)),
  _t('4', 'Gọi mẹ', null),
  _t('5', 'Đọc sách', DateTime(2026, 12, 22, 20)),
  _t('6', 'Gặp khách hàng', DateTime(2026, 12, 23, 9, 30)),
  _t('7', 'Tập gym', DateTime(2026, 12, 20, 6)),
  _t('8', 'Nộp bài tập', DateTime(2026, 12, 19, 22), done: true),
];

String _ds(int day, int hour, int minute) =>
    '2026-12-${day.toString().padLeft(2, '0')} '
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

class _Case {
  const _Case(this.question, this.type, [this.title, this.dueDate]);

  final String question;

  /// add, move, cancel hoặc answer.
  final String type;
  final String? title;
  final String? dueDate;

  Map<String, Object?> get gold => {
    'type': type,
    if (type == 'add') 'title': title,
    if (type == 'move' || type == 'cancel') 'taskTitle': title,
    if (type == 'add' || type == 'move') 'dueDate': dueDate,
  };
}

// 40 câu mới, cách diễn đạt khác bộ 30 câu.
final _cases = [
  // Thêm việc (10)
  _Case('cần nhớ mua thuốc lúc 18h hôm nay', 'add', 'Mua thuốc', _ds(20, 18, 0)),
  _Case('lên lịch họp với khách lúc 10h sáng mai', 'add', 'Họp với khách', _ds(21, 10, 0)),
  _Case('nhắc tôi đóng tiền điện ngày kia 9h', 'add', 'Đóng tiền điện', _ds(22, 9, 0)),
  _Case('thêm việc đi khám răng vào 16h30 mai', 'add', 'Đi khám răng', _ds(21, 16, 30)),
  _Case('ghi giúp tôi học tiếng Anh lúc 19h30 tối nay', 'add', 'Học tiếng Anh', _ds(20, 19, 30)),
  _Case('thêm việc ăn trưa với bạn lúc 12h hôm nay', 'add', 'Ăn trưa với bạn', _ds(20, 12, 0)),
  _Case('nhắc tôi gửi email cho sếp lúc 8h mai', 'add', 'Gửi email cho sếp', _ds(21, 8, 0)),
  _Case('thêm mua hoa lúc 17h ngày kia', 'add', 'Mua hoa', _ds(22, 17, 0)),
  _Case('thêm việc tưới cây', 'add', 'Tưới cây', null),
  _Case('nhớ giúp tôi gọi cho ngân hàng', 'add', 'Gọi cho ngân hàng', null),

  // Dời việc (10)
  _Case('đổi giờ họp nhóm thành 9h sáng mai', 'move', 'Họp nhóm', _ds(21, 9, 0)),
  _Case('dời nộp báo cáo sang 20h hôm nay', 'move', 'Nộp báo cáo', _ds(20, 20, 0)),
  _Case('chuyển đọc sách sang 8h ngày kia', 'move', 'Đọc sách', _ds(22, 8, 0)),
  _Case('dời tập gym sang 18h hôm nay', 'move', 'Tập gym', _ds(20, 18, 0)),
  _Case('đổi giờ đi chợ thành 19h hôm nay', 'move', 'Đi chợ', _ds(20, 19, 0)),
  _Case('chuyển gặp khách hàng sang 11h ngày mai', 'move', 'Gặp khách hàng', _ds(21, 11, 0)),
  _Case('dời họp nhóm sang 13h30 hôm nay', 'move', 'Họp nhóm', _ds(20, 13, 30)),
  _Case('dời đọc sách sang 22h tối nay', 'move', 'Đọc sách', _ds(20, 22, 0)),
  _Case('chuyển họp nhóm sang 17h ngày kia', 'move', 'Họp nhóm', _ds(22, 17, 0)),
  _Case('đổi giờ nộp báo cáo thành 8h30 sáng ngày kia', 'move', 'Nộp báo cáo', _ds(22, 8, 30)),

  // Hủy việc (7)
  _Case('hủy việc tập gym', 'cancel', 'Tập gym'),
  _Case('bỏ việc nộp báo cáo đi', 'cancel', 'Nộp báo cáo'),
  _Case('xóa việc đọc sách', 'cancel', 'Đọc sách'),
  _Case('không cần đi chợ nữa, hủy giúp tôi', 'cancel', 'Đi chợ'),
  _Case('xóa gặp khách hàng khỏi lịch', 'cancel', 'Gặp khách hàng'),
  _Case('hủy họp nhóm', 'cancel', 'Họp nhóm'),
  _Case('bỏ việc gọi mẹ', 'cancel', 'Gọi mẹ'),

  // Hỏi đáp (13): gồm cả câu hủy việc không có trong danh sách.
  _Case('hủy việc ăn trưa', 'answer'),
  _Case('có việc nào đã quá hạn không?', 'answer'),
  _Case('hôm nay tôi cần làm gì?', 'answer'),
  _Case('tuần này có việc gì?', 'answer'),
  _Case('việc gì nên làm trước?', 'answer'),
  _Case('nộp báo cáo lúc mấy?', 'answer'),
  _Case('đi chợ lúc mấy giờ?', 'answer'),
  _Case('bạn có thể làm gì?', 'answer'),
  _Case('tôi đã tiêu bao nhiêu tiền tháng này?', 'answer'),
  _Case('hôm nay trời có mưa không?', 'answer'),
  _Case('còn bao nhiêu việc chưa làm?', 'answer'),
  _Case('ngày mai có họp không?', 'answer'),
  _Case('kể cho tôi một câu chuyện cười', 'answer'),
];

ScheduleActionKind? _kindOf(String type) => switch (type) {
  'add' => ScheduleActionKind.add,
  'move' => ScheduleActionKind.move,
  'cancel' => ScheduleActionKind.cancel,
  _ => null,
};

/// Chấm một câu: đúng khi loại đúng, và với hành động thì tên và giờ đúng.
bool _score(_Case c, AssistantPlan plan) {
  if (c.type == 'answer') {
    return plan is AnswerPlan;
  }
  if (plan is! ActionPlan) {
    return false;
  }
  final a = plan.action;
  if (a.kind != _kindOf(c.type)) {
    return false;
  }
  final titleOk = _norm(a.title) == _norm(c.title ?? '');
  final expectedDue = c.dueDate == null ? null : DateTime.parse('${c.dueDate}:00');
  final dueOk = c.type == 'cancel' || a.dueDate == expectedDue ||
      (expectedDue == null && a.dueDate == null);
  return titleOk && dueOk;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('đánh giá 40 câu trên model trong app', (tester) async {
    expect(_cases.length, 40);
    final data = LifeData(tasks: _tasks, expenses: const [], now: _now);
    final out = <String>[];
    var valid = 0;
    var correct = 0;
    final byType = <String, int>{};
    final correctByType = <String, int>{};

    for (var i = 0; i < _cases.length; i++) {
      final c = _cases[i];
      final context = LifeAssistant.contextFor(data, c.question);
      final prompt = AssistantPlanner.promptFor(c.question, context, _now);
      final raw = await LocalAssistantLlm.replyAll(
        prompt,
        instruction: AssistantPlanner.instruction,
      );
      final plan = AssistantPlanner.resolve(
        raw: raw,
        source: '$context\n${c.question}',
        tasks: _tasks,
      );
      final ok = _score(c, plan);
      final isValidJson = raw.contains('{') && raw.contains('}');
      if (isValidJson) valid++;
      if (ok) correct++;
      byType[c.type] = (byType[c.type] ?? 0) + 1;
      if (ok) correctByType[c.type] = (correctByType[c.type] ?? 0) + 1;

      final line = jsonEncode({
        'id': i + 1,
        'question': c.question,
        'gold': c.gold,
        'raw': raw,
        'planType': plan.runtimeType.toString(),
        'correct': ok,
      });
      out.add(line);
      debugPrint('EVAL $line');
    }

    final summary = {
      'total': _cases.length,
      'jsonLike': valid,
      'correct': correct,
      'byType': {
        for (final t in byType.keys)
          t: '${correctByType[t] ?? 0}/${byType[t]}',
      },
    };
    debugPrint('EVAL_SUMMARY ${jsonEncode(summary)}');

    // Bộ chi tiêu viết tự nhiên: không lấy từ mẫu sinh ra, dùng để kiểm tra khả năng tổng quát.
    var expenseCorrect = 0;
    for (var i = 0; i < _expenseCases.length; i++) {
      final c = _expenseCases[i];
      final context = LifeAssistant.contextFor(data, c.question);
      final prompt = AssistantPlanner.promptFor(c.question, context, _now);
      final raw = await LocalAssistantLlm.replyAll(
        prompt,
        instruction: AssistantPlanner.instruction,
      );
      final plan = AssistantPlanner.resolve(
        raw: raw,
        source: '$context\n${c.question}',
        tasks: _tasks,
        question: c.question,
      );
      final ok = _scoreExpense(c, plan);
      if (ok) expenseCorrect++;
      final line = jsonEncode({
        'id': 'E${i + 1}',
        'question': c.question,
        'gold': c.gold,
        'raw': raw,
        'planType': plan.runtimeType.toString(),
        'correct': ok,
      });
      out.add(line);
      debugPrint('EVAL_EXP $line');
    }
    debugPrint(
      'EVAL_EXPENSE_SUMMARY {"total":${_expenseCases.length},"correct":$expenseCorrect}',
    );

    final dir = await getExternalStorageDirectory();
    if (dir != null) {
      File('${dir.path}/qwen-eval.jsonl').writeAsStringSync('${out.join('\n')}\n');
    }
  }, timeout: const Timeout(Duration(hours: 2)));
}

class _ExpenseCase {
  const _ExpenseCase(this.question, this.gold);

  final String question;

  /// Với khoản chi: {type, category, note, amount}. Với câu không phải khoản chi: {type: answer}.
  final Map<String, Object?> gold;
}

// Câu viết tự nhiên, không lấy từ mẫu sinh ra. Gồm cả câu không phải khoản chi.
const _expenseCases = <_ExpenseCase>[
  _ExpenseCase('hôm qua mình mua cà phê hết 45k', {'type': 'expense', 'category': 'food', 'note': 'cà phê', 'amount': 45000}),
  _ExpenseCase('mua cơm trưa 40 nghìn', {'type': 'expense', 'category': 'food', 'note': 'cơm trưa', 'amount': 40000}),
  _ExpenseCase('đổ xăng xe hết 60k', {'type': 'expense', 'category': 'transport', 'note': 'đổ xăng', 'amount': 60000}),
  _ExpenseCase('trả tiền nhà 3tr', {'type': 'expense', 'category': 'bills', 'note': 'tiền nhà', 'amount': 3000000}),
  _ExpenseCase('mua thuốc cảm 25k', {'type': 'expense', 'category': 'health', 'note': 'mua thuốc cảm', 'amount': 25000}),
  _ExpenseCase('vé xem phim 120k', {'type': 'expense', 'category': 'entertainment', 'note': 'vé xem phim', 'amount': 120000}),
  _ExpenseCase('đóng học phí 2tr5', {'type': 'expense', 'category': 'education', 'note': 'học phí', 'amount': 2500000}),
  _ExpenseCase('mua áo khoác 350k', {'type': 'expense', 'category': 'shopping', 'note': 'áo khoác', 'amount': 350000}),
  _ExpenseCase('gửi xe máy 5k', {'type': 'expense', 'category': 'transport', 'note': 'gửi xe', 'amount': 5000}),
  _ExpenseCase('cho em trai 200k', {'type': 'expense', 'category': 'other_expense', 'note': 'cho em trai', 'amount': 200000}),
  _ExpenseCase('uống trà sữa 30k', {'type': 'expense', 'category': 'food', 'note': 'trà sữa', 'amount': 30000}),
  _ExpenseCase('tiền wifi tháng này 150k', {'type': 'expense', 'category': 'bills', 'note': 'tiền wifi', 'amount': 150000}),
  _ExpenseCase('chi 99k mua sách giáo khoa', {'type': 'expense', 'category': 'education', 'note': 'mua sách giáo khoa', 'amount': 99000}),
  _ExpenseCase('ăn tối 65 nghìn', {'type': 'expense', 'category': 'food', 'note': 'ăn tối', 'amount': 65000}),
  // Không phải khoản chi: không được tạo đề xuất ghi chi tiêu.
  _ExpenseCase('nhận lương 15tr', {'type': 'answer'}),
  _ExpenseCase('tháng này tôi chi bao nhiêu', {'type': 'answer'}),
];

bool _scoreExpense(_ExpenseCase c, AssistantPlan plan) {
  if (c.gold['type'] == 'answer') {
    return plan is! ExpensePlan;
  }
  if (plan is! ExpensePlan) {
    return false;
  }
  final d = plan.draft;
  String fold(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  return d.amount == c.gold['amount'] &&
      d.categoryId == c.gold['category'] &&
      fold(d.note) == fold(c.gold['note'] as String);
}

