import '../models/task_model.dart';
import '../utils/vietnamese_text.dart';
import 'task_advisor.dart';

/// Hỏi đáp về công việc. Các câu hỏi có dạng cố định được trả lời bằng luật
/// của app, không cần model nên không bịa. Câu còn lại được gửi cho model kèm
/// ngữ cảnh từ [contextFor].
class TaskAssistant {
  TaskAssistant._();

  static const _maxContextTasks = 20;
  static const _maxRankedAnswer = 3;

  /// Trả về câu trả lời bằng luật, hoặc `null` nếu câu hỏi cần model.
  static String? answerDirectly(
    String question,
    List<TaskModel> tasks, {
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final text = foldVietnamese(question);
    final open = tasks.where((task) => !task.isCompleted).toList();

    if (_has(text, const ['qua han', 'tre han', 'qua deadline'])) {
      final overdue = open
          .where((task) => task.dueDate?.isBefore(currentTime) ?? false)
          .toList();
      return _listAnswer(
        overdue,
        empty: 'Không có công việc nào quá hạn.',
        header: (count) => 'Có $count việc quá hạn:',
      );
    }

    if (_has(text, const ['hom nay']) && _mentionsTask(text)) {
      final today = open
          .where((task) => _sameDay(task.dueDate, currentTime))
          .toList();
      return _listAnswer(
        today,
        empty: 'Hôm nay không có công việc nào đến hạn.',
        header: (count) => 'Hôm nay có $count việc:',
      );
    }

    // "Mai có việc gì?" cũng là ngày mai, nhưng "chị Mai" thì không.
    final asksTomorrow =
        _has(text, const ['ngay mai']) ||
        RegExp(r'^mai\b|\b(?:sang|trua|chieu|toi) mai\b').hasMatch(text) ||
        RegExp(r'\bmai\s*\?*$').hasMatch(question.trim());
    if (asksTomorrow && _mentionsTask(text)) {
      final tomorrow = open
          .where(
            (task) => _sameDay(
              task.dueDate,
              currentTime.add(const Duration(days: 1)),
            ),
          )
          .toList();
      return _listAnswer(
        tomorrow,
        empty: 'Ngày mai không có công việc nào đến hạn.',
        header: (count) => 'Ngày mai có $count việc:',
      );
    }

    if (_has(text, const ['bao nhieu viec', 'may viec', 'con viec'])) {
      if (open.isEmpty) {
        return 'Bạn không có công việc nào đang chờ.';
      }
      return 'Bạn còn ${open.length} công việc chưa xong.';
    }

    if (_has(text, const ['nen lam gi', 'lam gi truoc', 'viec gap'])) {
      final ranked = TaskAdvisor.rank(tasks).take(_maxRankedAnswer).toList();
      if (ranked.isEmpty) {
        return 'Bạn không có công việc nào đang chờ.';
      }
      final lines = [
        for (var i = 0; i < ranked.length; i++)
          '${i + 1}. ${ranked[i].title} (${TaskAdvisor.detail(ranked[i])})',
      ];
      return 'Nên làm trước:\n${lines.join('\n')}';
    }

    return null;
  }

  /// Ngữ cảnh gửi cho model: các việc chưa xong, đã xếp theo thứ tự của app.
  static String contextFor(List<TaskModel> tasks) {
    final ranked = TaskAdvisor.rank(tasks).take(_maxContextTasks).toList();
    if (ranked.isEmpty) {
      return 'Hiện không có công việc nào đang chờ.';
    }
    return TaskAdvisor.describe(ranked);
  }

  /// Prompt cho model: ngữ cảnh kèm câu hỏi của người dùng.
  static String promptFor(String question, List<TaskModel> tasks) {
    return 'Dữ liệu công việc của người dùng:\n${contextFor(tasks)}\n\n'
        'Câu hỏi: $question\n'
        'Chỉ trả lời dựa trên dữ liệu trên. Nếu dữ liệu không có thông tin đó, '
        'hãy nói rõ là không có.';
  }

  static String _listAnswer(
    List<TaskModel> items, {
    required String empty,
    required String Function(int count) header,
  }) {
    if (items.isEmpty) {
      return empty;
    }
    items.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final lines = [for (final task in items) '- ${task.title}'];
    return '${header(items.length)}\n${lines.join('\n')}';
  }

  static bool _has(String text, List<String> phrases) =>
      phrases.any((phrase) => text.contains(phrase));

  /// Câu hỏi về ngày chỉ được trả lời bằng luật khi nhắc tới công việc, lịch,
  /// hạn hoặc hỏi "có gì". "Hôm nay thời tiết thế nào?" không có từ nào trong số này.
  static final _taskWord = RegExp(
    r'\b(viec|cong viec|lich|han|deadline|co gi)\b',
  );

  static bool _mentionsTask(String text) => _taskWord.hasMatch(text);

  static bool _sameDay(DateTime? value, DateTime day) {
    if (value == null) {
      return false;
    }
    return value.year == day.year &&
        value.month == day.month &&
        value.day == day.day;
  }
}
