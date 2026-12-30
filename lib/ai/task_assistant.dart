import '../models/task_model.dart';
import '../utils/vietnamese_text.dart';
import '../utils/voice_task_parser.dart';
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

    final when = _answerWhen(question, tasks, currentTime);
    if (when != null) {
      return when;
    }

    // "Thứ 7 có việc gì?", "Ngày kia có gì?", "25/12 có việc gì?".
    if (_namedDay.hasMatch(text) &&
        _mentionsTask(text) &&
        _questionWord.hasMatch(text)) {
      final day = dayIn(question, currentTime);
      if (day != null) {
        final label = '${weekdays[day.weekday - 1]} ${day.day}/${day.month}';
        return _listAnswer(
          open.where((task) => _sameDay(task.dueDate, day)).toList(),
          empty: '$label không có công việc nào đến hạn.',
          header: (count) => '$label có $count việc:',
          withTime: true,
        );
      }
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

  /// Ngày được nhắc trong câu: "thứ 7", "ngày kia", "25/12".
  static DateTime? dayIn(String text, DateTime now) {
    // Có giờ cuối ngày thì "thứ 7" hỏi đúng hôm thứ Bảy là hôm nay.
    final asked = '${text.replaceAll('?', ' ')} lúc 23:59';
    final day = VoiceTaskParser.acrossNewYear(
      asked,
      VoiceTaskParser.parse(
        asked,
        now: now,
        rollPastDateToNextYear: false,
      ).dueDate,
      now,
    );
    return day == null ? null : DateTime(day.year, day.month, day.day);
  }

  static const weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];

  static final _namedDay = RegExp(
    r'\b(?:thu (?:[2-7]|hai|ba|tu|nam|sau|bay)|chu nhat|ngay (?:kia|mot|\d{1,2})|'
    r'\d{1,2}/\d{1,2}|\d{1,2} thang \d{1,2})\b',
  );

  static final _questionWord = RegExp(r'\?|\b(?:gi|nao|may|bao nhieu|khong)\b');

  static final _whenPattern = RegExp(
    r'\b(?:may gio|khi nao|bao gio|luc nao|ngay nao|hom nao|thu may)\b',
  );

  /// Câu hỏi một việc diễn ra lúc nào: "Khi nào họp nhóm?".
  static bool asksWhen(String question) =>
      _whenPattern.hasMatch(foldVietnamese(question));

  /// Từ dùng để hỏi, không thuộc tên việc.
  static const _askingWords = {
    'khi', 'nào', 'bao', 'giờ', 'mấy', 'lúc', 'ngày', 'hôm', 'thứ', 'thì', //
    'là', 'có', 'việc', 'lịch', 'của', 'tôi', 'mình', 'vậy', 'thế', 'à', //
    'nhỉ', 'cho', 'hỏi', 'biết', 'vào', 'đến', 'hạn', 'phải', 'cần', 'nay', //
    'diễn', 'ra', 'bắt', 'đầu', 'deadline',
  };
  static const _countdownWords = {'còn', 'nhiêu', 'nữa', 'tới'};

  static final _countdownPattern = RegExp(
    r'\bcon (?:bao nhieu|may) ngay (?:nua )?(?:den|toi|la|thi)\b|'
    r'\b(?:bao nhieu|may) ngay nua (?:den|toi|la|thi)\b',
  );

  /// "Còn bao nhiêu ngày đến họp nhóm?".
  static bool asksCountdown(String question) =>
      _countdownPattern.hasMatch(foldVietnamese(question));

  static String? _answerWhen(
    String question,
    List<TaskModel> tasks,
    DateTime now,
  ) {
    final countdown = asksCountdown(question);
    if (!countdown && !asksWhen(question)) {
      return null;
    }
    final asked = VietnameseWords(question);
    final skipped = {..._askingWords, if (countdown) ..._countdownWords};
    final words = asked.words.where((word) {
      final isAsking =
          skipped.contains(word) ||
          (foldVietnamese(word) == word &&
              skipped.any((asking) => foldVietnamese(asking) == word));
      return !isAsking;
    }).toList();
    // "Mai mấy giờ họp?" nói ngày mai, "gặp chị Mai lúc mấy giờ" là tên người.
    final withoutTomorrow = words.where((word) => word != 'mai').toList();
    for (final wanted in [words, withoutTomorrow]) {
      if (wanted.isEmpty) {
        continue;
      }
      final matches = tasks.where((task) {
        final title = VietnameseWords(task.title);
        return wanted.every(
          (word) =>
              title.contains(word) ||
              title.words.any((own) => foldVietnamese(own) == word),
        );
      }).toList();
      if (matches.isEmpty) {
        continue;
      }
      final open = matches.where((task) => !task.isCompleted).toList();
      if (open.isEmpty) {
        return '"${matches.first.title}" đã hoàn thành.';
      }
      open.sort(
        (a, b) => (a.dueDate ?? DateTime(9999)).compareTo(
          b.dueDate ?? DateTime(9999),
        ),
      );
      return open
          .take(_maxRankedAnswer)
          .map(
            (task) => countdown
                ? '${_whenLine(task)}${_daysLeft(task, now)}'
                : _whenLine(task),
          )
          .join('\n');
    }
    return null;
  }

  static String _daysLeft(TaskModel task, DateTime now) {
    final due = task.dueDate;
    if (due == null) {
      return '';
    }
    // Tính theo UTC để đổi giờ mùa không làm lệch một ngày.
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return switch (days) {
      0 => ' Là hôm nay.',
      < 0 => ' Đã qua ${-days} ngày.',
      _ => ' Tức là còn $days ngày nữa.',
    };
  }

  static String _whenLine(TaskModel task) {
    final due = task.dueDate;
    if (due == null) {
      return '"${task.title}" chưa đặt ngày giờ.';
    }
    final time = timeOf(due);
    return '"${task.title}": ${weekdays[due.weekday - 1]} '
        '${due.day}/${due.month}${time.isEmpty ? '' : ' lúc $time'}.';
  }

  /// 23:59 là hạn "trong ngày", không phải giờ hẹn.
  static String timeOf(DateTime due) => due.hour == 23 && due.minute == 59
      ? ''
      : '${due.hour.toString().padLeft(2, '0')}:'
            '${due.minute.toString().padLeft(2, '0')}';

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
    bool withTime = false,
  }) {
    if (items.isEmpty) {
      return empty;
    }
    items.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final lines = [
      for (final task in items)
        withTime && timeOf(task.dueDate!).isNotEmpty
            ? '- ${timeOf(task.dueDate!)} ${task.title}'
            : '- ${task.title}',
    ];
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
