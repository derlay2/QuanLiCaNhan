import '../models/task_model.dart';
import '../utils/quick_schedule_command.dart';
import '../utils/task_options.dart';
import '../utils/voice_task_parser.dart';
import '../utils/vietnamese_text.dart';
import 'life_assistant.dart';
import 'task_assistant.dart';
import 'task_categorizer.dart';

/// Hành động mà trợ lý đề xuất. Chỉ thực hiện khi người dùng bấm xác nhận.
enum ScheduleActionKind { add, move, cancel }

class ScheduleAction {
  const ScheduleAction({
    required this.kind,
    required this.title,
    this.dueDate,
    this.endAt,
    this.dueDates = const [],
    this.recurrence = TaskRecurrence.none,
    this.taskId,
    this.categoryId,
  });

  final ScheduleActionKind kind;
  final String title;
  final DateTime? dueDate;
  final DateTime? endAt;

  /// Mỗi ngày tạo một việc khi câu nói nhiều thứ. Rỗng khi chỉ có một ngày.
  final List<DateTime> dueDates;
  final TaskRecurrence recurrence;
  final String? taskId;

  /// Danh mục tự đoán từ nội dung khi thêm việc. `null` nghĩa là mặc định.
  final String? categoryId;
}

class ScheduleReply {
  const ScheduleReply({required this.text, this.action});

  final String text;
  final ScheduleAction? action;
}

/// Trợ lý trên màn hình chính: đặt lịch, dời hoặc hủy việc và tóm tắt theo khoảng
/// thời gian. Mọi xử lý chạy bằng luật trên máy, nên không bịa lịch.
class ScheduleChat {
  ScheduleChat._();

  static const _weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];

  static final _commandVerb = RegExp(r'^(them|tao|huy|xoa|doi|chuyen)(\s|$)');

  /// Câu thêm lịch nhắc chỉ có từ lệnh, không có nội dung: "thêm lịch nhắc".
  static final _reminderIntent = RegExp(r'^(them|tao|dat|ghi|nhac)(\s|$)');

  static const helpText =
      'Mình có thể giúp bạn:\n'
      '• Đặt lịch: "Thêm Nộp báo cáo mai 17h"\n'
      '• Dời việc: "Dời Nộp báo cáo sang thứ sáu"\n'
      '• Hủy việc: "Hủy Họp nhóm"\n'
      '• Tóm tắt: "Tuần này có gì?", "3 ngày tới"\n'
      '• Hỏi nhanh: "Việc nào quá hạn?", "Hôm nay có việc gì?"';

  /// [data] chỉ cần khi test; app để trống và dữ liệu được đọc từ máy.
  static ScheduleReply reply(
    String input,
    List<TaskModel> tasks, {
    DateTime? now,
    LifeData? data,
  }) {
    final current = now ?? DateTime.now();
    final question = input.trim();
    if (question.isEmpty) {
      return const ScheduleReply(text: helpText);
    }

    // 0. Câu thêm lịch nhắc nhưng thiếu nội dung: hỏi lại, không tạo gì.
    final folded = ' ${foldVietnamese(question)} ';
    if (_reminderIntent.hasMatch(foldVietnamese(question)) &&
        VoiceTaskParser.parse(question, now: current).title.trim().isEmpty) {
      return const ScheduleReply(
        text: 'Bạn muốn nhắc việc gì? Ví dụ: "nộp báo cáo mai 17h".',
      );
    }

    // 1. Lệnh có tiền tố: thêm, dời, hủy.
    final command = QuickScheduleCommandParser.parse(
      question,
      tasks,
      now: current,
    );
    // Câu bắt đầu bằng động từ lệnh nhưng không hợp lệ (ví dụ hủy việc không có)
    // vẫn trả lời bằng thông báo lỗi, không chuyển sang hỏi đáp.
    final startsWithCommand = _commandVerb.hasMatch(foldVietnamese(question));
    if (command.isValid || startsWithCommand) {
      return _fromCommand(command);
    }

    // 2. "Tuần này tôi chi bao nhiêu?" là hỏi chi tiêu, không phải xem lịch.
    // Chỉ đọc kho dữ liệu khi câu hỏi thật sự cần.
    late final life = data ?? LifeData.load(tasks, now: current);
    if (LifeAssistant.isFinanceQuestion(question)) {
      final answer = LifeAssistant.answerDirectly(question, life);
      if (answer != null) {
        return ScheduleReply(text: answer);
      }
    }

    // 3. Tóm tắt theo tuần hoặc theo số ngày tới.
    final range = _asksForSummary(folded)
        ? _summaryRange(folded, current)
        : null;
    if (range != null) {
      return ScheduleReply(
        text: rangeSummary(tasks, range.$1, range.$2, now: current),
      );
    }

    // 4. Câu hỏi nhanh: quá hạn, hôm nay, ngày mai, chi tiêu, sức khỏe.
    final direct = LifeAssistant.answerDirectly(question, life);
    if (direct != null) {
      return ScheduleReply(text: direct);
    }

    // 5. Câu không có tiền tố nhưng có thời gian rõ: đề nghị thêm việc.
    if (!_looksLikeQuestion(folded)) {
      final parsed = VoiceTaskParser.parse(question, now: current);
      if (parsed.dueDate == null && parsed.warning != null) {
        return ScheduleReply(text: _sentence(parsed.warning!));
      }
      if (parsed.dueDate != null && parsed.title.trim().isEmpty) {
        return ScheduleReply(
          text: 'Bạn muốn thêm việc gì vào ${_shortDate(parsed.dueDate!)}?',
        );
      }
      if (parsed.dueDate != null && parsed.title.trim().isNotEmpty) {
        return ScheduleReply(
          text: _withWarning(
            _addQuestion(
              parsed.title,
              parsed.dueDate!,
              parsed.endAt,
              parsed.dueDates,
              parsed.recurrence ?? TaskRecurrence.none,
            ),
            parsed.warning,
          ),
          action: ScheduleAction(
            kind: ScheduleActionKind.add,
            title: parsed.title,
            dueDate: parsed.dueDate,
            endAt: parsed.endAt,
            dueDates: parsed.dueDates,
            recurrence: parsed.recurrence ?? TaskRecurrence.none,
            categoryId: TaskCategorizer.suggest(parsed.title),
          ),
        );
      }
    }

    // Hỏi giờ của một việc không có trong danh sách.
    if (TaskAssistant.asksWhen(question)) {
      return const ScheduleReply(
        text:
            'Mình không thấy việc nào khớp tên đó. Bạn thử gõ đúng tên việc '
            'nhé.',
      );
    }
    return const ScheduleReply(text: helpText);
  }

  /// "Thêm X lúc ...?", hoặc liệt kê từng ngày khi tạo nhiều việc.
  static String _addQuestion(
    String title,
    DateTime due,
    DateTime? endAt,
    List<DateTime> dueDates,
    TaskRecurrence recurrence,
  ) {
    final repeat = recurrence == TaskRecurrence.none
        ? ''
        : ', lặp ${recurrence.label.toLowerCase()}';
    if (dueDates.length < 2) {
      return 'Thêm "$title" lúc ${_formatSpan(due, endAt)}$repeat?';
    }
    final time = endAt == null ? _hhmm(due) : '${_hhmm(due)}-${_hhmm(endAt)}';
    return 'Thêm ${dueDates.length} việc "$title" lúc $time$repeat?\n'
        '${dueDates.map((day) => '• ${_dayLabel(day)}').join('\n')}';
  }

  static ScheduleReply _fromCommand(QuickScheduleCommand command) {
    switch (command.action) {
      case QuickScheduleAction.add:
        final due = command.dueDate;
        return ScheduleReply(
          text: _withWarning(
            due == null
                ? 'Thêm "${command.title}"?'
                : _addQuestion(
                    command.title!,
                    due,
                    command.endAt,
                    command.dueDates,
                    command.recurrence,
                  ),
            command.warning,
          ),
          action: ScheduleAction(
            kind: ScheduleActionKind.add,
            title: command.title!,
            dueDate: due,
            endAt: command.endAt,
            dueDates: command.dueDates,
            recurrence: command.recurrence,
            categoryId: TaskCategorizer.suggest(command.title!),
          ),
        );
      case QuickScheduleAction.move:
      case QuickScheduleAction.cancel:
        if (command.candidates.isEmpty) {
          return const ScheduleReply(
            text: 'Không tìm thấy công việc nào khớp tên đó.',
          );
        }
        if (command.candidates.length > 1) {
          final names = command.candidates
              .map((t) => '• ${t.title}')
              .join('\n');
          return ScheduleReply(
            text: 'Có nhiều việc khớp, bạn nói rõ hơn nhé:\n$names',
          );
        }
        final task = command.candidates.single;
        if (command.action == QuickScheduleAction.cancel) {
          return ScheduleReply(
            text: 'Hủy "${task.title}"?',
            action: ScheduleAction(
              kind: ScheduleActionKind.cancel,
              title: task.title,
              taskId: task.id,
            ),
          );
        }
        final due = command.dueDate;
        return ScheduleReply(
          text: due == null
              ? 'Chưa nhận ra thời gian mới.'
              : _withWarning(
                  'Dời "${task.title}" sang '
                  '${_formatSpan(due, command.endAt)}?',
                  command.warning,
                ),
          action: due == null
              ? null
              : ScheduleAction(
                  kind: ScheduleActionKind.move,
                  title: task.title,
                  dueDate: due,
                  endAt: command.endAt,
                  taskId: task.id,
                ),
        );
      case QuickScheduleAction.invalid:
        return ScheduleReply(text: command.error ?? helpText);
    }
  }

  /// Câu hỏi hoặc câu chỉ nói khoảng thời gian ("lịch tuần sau") là xin tóm tắt.
  /// Có nội dung khác ("họp khách tuần sau") thì là đặt lịch.
  static bool _asksForSummary(String folded) =>
      _looksLikeQuestion(folded) ||
      folded.replaceAll(_summaryWords, ' ').trim().isEmpty;

  static final _summaryWords = RegExp(
    r'(?<=^|\s)(?:tuan|nay|toi|sau|ngay|nua|tiep|theo|\d+|hai|ba|bon|nam|bay|tam|'
    r'chin|muoi|may|lich|viec|cong|tom|tat|xem|cho|cua|minh|trong|cac|co|'
    r'nhung|ke|hoach|liet|di|het|biet)(?=\s|$)|[^a-z0-9\s]',
  );

  static String _withWarning(String text, String? warning) =>
      warning == null ? text : '$text\n${_sentence(warning)}';

  static String _sentence(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  static String _formatSpan(DateTime start, DateTime? end) =>
      end == null ? _formatDate(start) : '${_formatDate(start)}-${_hhmm(end)}';

  /// Khoảng thời gian cần tóm tắt, `null` nếu câu không hỏi về tuần hoặc số ngày.
  static (DateTime, DateTime)? _summaryRange(String folded, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (folded.contains(' tuan nay ') || folded.contains(' tuan nay?')) {
      return weekRange(now);
    }
    if (folded.contains(' tuan toi ') || folded.contains(' tuan sau ')) {
      return weekRange(now, weeksAhead: 1);
    }
    if (folded.contains(' tuan ') && folded.contains(' co gi ')) {
      return weekRange(now);
    }

    // "3 ngày tới", "hai ngày nữa", "mấy ngày tới" (mặc định 3 ngày).
    final match = RegExp(
      r' (\d{1,2}|hai|ba|bon|nam|sau|bay|tam|chin|muoi|may) ngay (toi|nua|tiep)',
    ).firstMatch(folded);
    if (match == null) {
      return null;
    }
    final word = match.group(1)!;
    final days = word == 'may' ? 3 : _numberWord(word);
    if (days == null || days <= 0) {
      return null;
    }
    return (today, today.add(Duration(days: days)));
  }

  /// Tuần bắt đầu từ thứ Hai. [weeksAhead] = 1 là tuần tới.
  static (DateTime, DateTime) weekRange(DateTime now, {int weeksAhead = 0}) {
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final start = monday.add(Duration(days: 7 * weeksAhead));
    return (start, start.add(const Duration(days: 7)));
  }

  /// Danh sách việc chưa xong có hạn trong [from, to), nhóm theo ngày.
  static String rangeSummary(
    List<TaskModel> tasks,
    DateTime from,
    DateTime to, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final inRange = tasks.where((task) {
      final due = task.dueDate;
      return !task.isCompleted &&
          due != null &&
          !due.isBefore(from) &&
          due.isBefore(to);
    }).toList()..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

    final period =
        'từ ${_shortDate(from)} đến ${_shortDate(to.subtract(const Duration(days: 1)))}';
    final buffer = StringBuffer();

    if (inRange.isEmpty) {
      buffer.write('Không có việc nào $period.');
    } else {
      buffer.write('${inRange.length} việc $period:');
      DateTime? lastDay;
      for (final task in inRange) {
        final due = task.dueDate!;
        final day = DateTime(due.year, due.month, due.day);
        if (lastDay != day) {
          buffer.write('\n${_dayLabel(day)}');
          lastDay = day;
        }
        buffer.write('\n  ${_hhmm(due)}  ${task.title}');
      }
    }

    final overdue = tasks
        .where(
          (t) =>
              !t.isCompleted &&
              t.dueDate != null &&
              t.dueDate!.isBefore(current),
        )
        .length;
    if (overdue > 0 && from.isBefore(current)) {
      buffer.write('\n\nCòn $overdue việc đã quá hạn.');
    }
    return buffer.toString();
  }

  static bool _looksLikeQuestion(String folded) {
    return folded.contains('?') ||
        folded.contains(' gi ') ||
        folded.contains(' nao ') ||
        folded.contains(' bao nhieu ') ||
        folded.contains(' khi nao ');
  }

  static int? _numberWord(String word) {
    const map = {
      'hai': 2,
      'ba': 3,
      'bon': 4,
      'nam': 5,
      'sau': 6,
      'bay': 7,
      'tam': 8,
      'chin': 9,
      'muoi': 10,
    };
    return int.tryParse(word) ?? map[word];
  }

  static String _dayLabel(DateTime day) =>
      '${_weekdays[day.weekday - 1]} ${_shortDate(day)}';

  static String _shortDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';

  static String _hhmm(DateTime date) =>
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  static String _formatDate(DateTime date) =>
      '${_dayLabel(date)} ${_hhmm(date)}';
}
