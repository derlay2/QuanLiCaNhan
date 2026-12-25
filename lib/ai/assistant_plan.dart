import 'dart:convert';

import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/vietnamese_text.dart';
import 'llm_guard.dart';
import 'schedule_chat.dart';
import 'task_categorizer.dart';

/// Kết quả của trợ lý sau khi đã kiểm tra đầu ra của model.
sealed class AssistantPlan {
  const AssistantPlan(this.text);

  /// Nội dung hiển thị cho người dùng.
  final String text;
}

/// Câu trả lời thuần, đã bám dữ liệu.
class AnswerPlan extends AssistantPlan {
  const AnswerPlan(super.text);
}

/// Hành động đề xuất. Chỉ thực hiện khi người dùng bấm xác nhận.
class ActionPlan extends AssistantPlan {
  const ActionPlan(super.text, this.action);

  final ScheduleAction action;
}

/// Khoản chi đã kiểm tra, chờ người dùng xác nhận rồi mới lưu.
class ExpenseDraft {
  const ExpenseDraft({
    required this.amount,
    required this.categoryId,
    required this.date,
    this.note = '',
  });

  final int amount;
  final String categoryId;
  final DateTime date;
  final String note;
}

/// Đề xuất ghi chi tiêu. Số tiền luôn lấy từ câu hỏi bằng [ExpenseTextParser],
/// model chỉ chọn danh mục và ghi chú.
class ExpensePlan extends AssistantPlan {
  const ExpensePlan(super.text, this.draft);

  final ExpenseDraft draft;
}

/// Biến đầu ra JSON của model thành [AssistantPlan] đã kiểm tra.
///
/// Model nhỏ hay sai định dạng hoặc bịa, nên mọi thứ đều được kiểm tra bằng code:
/// - JSON hỏng hoặc dạng lạ: không tin, trả lời từ chối.
/// - Tên việc (move/cancel) phải khớp đúng một việc chưa xong.
/// - Ngày giờ và tên việc mới phải có trong dữ liệu người dùng đã gửi.
/// - Dòng xác nhận do code tạo, không lấy từ model.
class AssistantPlanner {
  AssistantPlanner._();

  static const refusal =
      'Trợ lý chưa trả lời chắc chắn được. Hãy hỏi cụ thể hơn hoặc xem danh sách việc.';

  static const _maxTitleLength = 120;

  /// Chỉ dẫn cố định: model chỉ trả về đúng một đối tượng JSON.
  static const instruction =
      'Bạn là trợ lý cá nhân. Chỉ trả lời bằng tiếng Việt, chỉ trả về đúng một '
      'đối tượng JSON, không viết gì khác. Chọn một dạng:\n'
      '{"type":"answer","text":"tối đa 2 câu, chỉ dựa trên dữ liệu"}\n'
      '{"type":"add","title":"tên việc","dueDate":"yyyy-MM-dd HH:mm"}\n'
      '{"type":"move","taskTitle":"tên việc có sẵn","dueDate":"yyyy-MM-dd HH:mm"}\n'
      '{"type":"cancel","taskTitle":"tên việc có sẵn"}\n'
      '{"type":"expense","category":"food|transport|shopping|bills|entertainment|health|education|other_expense","note":"nội dung khoản chi"}\n'
      'Chỉ dùng add, move, cancel khi người dùng yêu cầu rõ. taskTitle phải giống '
      'hệt tên trong dữ liệu. Chỉ dùng expense khi người dùng nói đã tiêu hoặc muốn '
      'ghi một khoản chi, note lấy đúng từ trong câu hỏi. Không tự tính số liệu. '
      'Nếu không chắc, dùng dạng answer và nói rõ là không có thông tin.';

  /// Prompt gửi model: ngày hôm nay, dữ liệu đã tính sẵn và câu hỏi.
  static String promptFor(String question, String context, DateTime now) {
    return 'Hôm nay là ${_dateKey(now)}.\n'
        'Dữ liệu của người dùng:\n$context\n\n'
        'Yêu cầu: $question';
  }

  /// [source] là toàn bộ dữ liệu model đã đọc (ngữ cảnh và câu hỏi), dùng để kiểm tra.
  /// [question] là câu hỏi gốc của người dùng. Số tiền của khoản chi chỉ lấy từ đây,
  /// không lấy từ ngữ cảnh, nên có thể bỏ trống nếu không cần ghi chi tiêu.
  static AssistantPlan resolve({
    required String raw,
    required String source,
    required List<TaskModel> tasks,
    String? question,
  }) {
    final json = _decodeObject(raw);
    if (json == null) {
      // Không phải JSON: chỉ nhận khi là văn bản thường và bám dữ liệu.
      final text = raw.trim();
      if (text.isEmpty || text.startsWith('{') || text.startsWith('[')) {
        return const AnswerPlan(refusal);
      }
      return _groundedAnswer(text, source);
    }

    switch (json['type']) {
      case 'answer':
        final text = json['text'];
        return text is String && text.trim().isNotEmpty
            ? _groundedAnswer(text.trim(), source)
            : const AnswerPlan(refusal);
      case 'add':
        return _add(json, source) ?? const AnswerPlan(refusal);
      case 'move':
        return _move(json, source, tasks) ?? const AnswerPlan(refusal);
      case 'cancel':
        return _cancel(json, tasks) ?? const AnswerPlan(refusal);
      case 'expense':
        return _expense(json, question ?? '') ?? const AnswerPlan(refusal);
      default:
        return const AnswerPlan(refusal);
    }
  }

  static AssistantPlan _groundedAnswer(String text, String source) {
    return LlmGuard.isGrounded(text, source)
        ? AnswerPlan(text)
        : const AnswerPlan(refusal);
  }

  static AssistantPlan? _add(Map<String, dynamic> json, String source) {
    final title = _cleanTitle(json['title']);
    if (title == null || !LlmGuard.hasOnlySourceWords(title, source)) {
      return null;
    }
    final due = _parseDue(json['dueDate'], source);
    if (due.invalid) {
      return null;
    }
    final date = due.value;
    return ActionPlan(
      date == null
          ? 'Thêm "$title"?'
          : 'Thêm "$title" lúc ${_formatDate(date)}?',
      ScheduleAction(
        kind: ScheduleActionKind.add,
        title: title,
        dueDate: date,
        categoryId: TaskCategorizer.suggest(title),
      ),
    );
  }

  static AssistantPlan? _move(
    Map<String, dynamic> json,
    String source,
    List<TaskModel> tasks,
  ) {
    final task = _matchOpenTask(json['taskTitle'], tasks);
    final due = _parseDue(json['dueDate'], source);
    if (task == null || due.invalid || due.value == null) {
      return null;
    }
    final date = due.value!;
    return ActionPlan(
      'Dời "${task.title}" sang ${_formatDate(date)}?',
      ScheduleAction(
        kind: ScheduleActionKind.move,
        title: task.title,
        dueDate: date,
        taskId: task.id,
      ),
    );
  }

  static AssistantPlan? _cancel(
    Map<String, dynamic> json,
    List<TaskModel> tasks,
  ) {
    final task = _matchOpenTask(json['taskTitle'], tasks);
    if (task == null) {
      return null;
    }
    return ActionPlan(
      'Hủy "${task.title}"?',
      ScheduleAction(
        kind: ScheduleActionKind.cancel,
        title: task.title,
        taskId: task.id,
      ),
    );
  }

  static AssistantPlan? _expense(Map<String, dynamic> json, String question) {
    if (question.trim().isEmpty) {
      return null;
    }
    final parsed = ExpenseTextParser.parse(question);
    final amount = parsed.amount;
    // Thiếu số tiền trong câu hỏi, là khoản thu hoặc chỉ rút tiền: không ghi.
    if (amount == null || amount <= 0 || parsed.isIncome || parsed.isTransfer) {
      return null;
    }
    final categoryId = json['category'];
    if (categoryId is! String ||
        !expenseCategories.any((c) => !c.isIncome && c.id == categoryId)) {
      return null;
    }
    final rawNote = json['note'];
    final note = rawNote is String ? rawNote.trim() : '';
    if (note.length > _maxTitleLength || !_allWordsIn(note, question)) {
      return null;
    }
    final date = parsed.date ?? DateTime.now();
    final draft = ExpenseDraft(
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note,
    );
    final label = expenseCategoryFor(categoryId).label;
    return ExpensePlan(
      'Ghi chi tiêu ${formatMoney(amount)} ($label)'
      '${note.isEmpty ? '' : ' "$note"'}?',
      draft,
    );
  }

  /// Mọi chữ trong [text] (kể cả từ ngắn) đều phải có trong [source], không phân biệt dấu.
  /// Chặt hơn [LlmGuard], vì ghi chú chi tiêu thường gồm các từ ngắn như "bún", "bò".
  static bool _allWordsIn(String text, String source) {
    final sourceWords = _wordsOf(source);
    return _wordsOf(text).every(sourceWords.contains);
  }

  static Set<String> _wordsOf(String text) => RegExp(
    r'[a-z0-9]+',
  ).allMatches(_fold(text)).map((m) => m.group(0)!).toSet();

  /// Việc chưa xong có tên khớp (không phân biệt dấu) đúng một việc. Khác 0 hoặc
  /// nhiều hơn một việc thì coi là không rõ.
  static TaskModel? _matchOpenTask(Object? rawTitle, List<TaskModel> tasks) {
    if (rawTitle is! String) {
      return null;
    }
    final wanted = _fold(rawTitle);
    if (wanted.isEmpty) {
      return null;
    }
    final matches = tasks
        .where((task) => !task.isCompleted && _fold(task.title) == wanted)
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  static String? _cleanTitle(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final title = raw.trim();
    if (title.isEmpty || title.length > _maxTitleLength) {
      return null;
    }
    return title;
  }

  /// Ngày giờ tùy chọn. [invalid] là `true` khi có giá trị nhưng không đọc được
  /// hoặc không có trong nguồn.
  static ({bool invalid, DateTime? value}) _parseDue(
    Object? raw,
    String source,
  ) {
    if (raw == null) {
      return (invalid: false, value: null);
    }
    if (raw is! String) {
      return (invalid: true, value: null);
    }
    final text = raw.trim();
    final date = DateTime.tryParse(text);
    if (date == null || !LlmGuard.hasKnownTimes(text, source)) {
      return (invalid: true, value: null);
    }
    return (invalid: false, value: date);
  }

  /// Lấy đối tượng JSON đầu tiên trong [raw]; `null` nếu không đọc được.
  static Map<String, dynamic>? _decodeObject(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw.substring(start, end + 1));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static String _fold(String text) =>
      foldVietnamese(text).toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _dateKey(DateTime date) =>
      '${date.year}-${_two(date.month)}-${_two(date.day)}';

  static String _formatDate(DateTime date) =>
      '${_two(date.day)}/${_two(date.month)} ${_two(date.hour)}:${_two(date.minute)}';

  static String _two(int value) => value.toString().padLeft(2, '0');
}
