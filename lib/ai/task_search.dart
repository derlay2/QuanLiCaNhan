import '../models/task_model.dart';
import '../utils/vietnamese_text.dart';
import 'task_assistant.dart';

/// Tìm việc cho trợ lý: theo nội dung (tên, việc con, ghi chú) và theo buổi
/// hoặc giờ. Chỉ dùng luật, kết quả lấy thẳng từ dữ liệu nên không bịa.
class TaskSearch {
  TaskSearch._();

  static const _maxResults = 5;
  static const _maxListed = 10;

  /// `null` khi câu không phải câu tìm việc, hoặc tìm mà không thấy gì.
  static String? answer(
    String question,
    List<TaskModel> tasks, {
    DateTime? now,
  }) {
    final text = _Asked(question);
    return _subtasksOf(text, tasks) ??
        _byContent(text, tasks, now ?? DateTime.now()) ??
        _byTime(text, tasks, now ?? DateTime.now());
  }

  /// Nội dung của câu "Tìm ..." không nói ngày giờ. Dùng khi [answer] không thấy
  /// gì, để báo rõ là không có thay vì lặng lẽ đề nghị thêm việc mới.
  static String? missing(String question, {DateTime? now}) {
    final text = _Asked(question);
    final query = _contentQuery(text);
    if (query == null || _When.take(text, now ?? DateTime.now()) != null) {
      return null;
    }
    return query;
  }

  /// Việc có [query] trong tên, việc con hoặc ghi chú. Dùng cho ô "Tìm việc".
  static bool matches(TaskModel task, String query) {
    final wanted = foldVietnamese(query);
    return wanted.isEmpty ||
        foldVietnamese(task.title).contains(wanted) ||
        foldVietnamese(task.note).contains(wanted) ||
        task.subtasks.any((s) => foldVietnamese(s.title).contains(wanted));
  }

  // ---------------------------------------------------------------- Việc con

  static final _subtaskPhrase = RegExp(
    r'\b(?:cong )?viec con\b(?! lai)|\b(?:viec nho|muc con|noi dung con|nhiem vu con|'
    r'buoc nao|cac buoc|nhung buoc|may buoc)\b',
  );
  static final _listVerb = RegExp(
    r'^(?:xem|liet ke|cac|nhung|(?:cong )?viec con|noi dung con|muc con)\b',
  );
  static final _notDone = RegExp(
    r'\b(?:chua (?:xong|lam|hoan thanh)|con lai)\b',
  );
  static final _done = RegExp(r'\b(?:da (?:xong|lam|hoan thanh)|xong roi)\b');
  static const _subtaskFiller = {
    'co', 'nhung', 'cac', 'nao', 'gi', 'cua', 'trong', 'xem', 'liet', 'ke', //
    'la', 'gom', 'bao', 'may', 'nhieu', 'viec', 'cong', 'cho', 'toi', 'minh', //
    'thi', 'khong', 'vay', 'the', 'can', 'phai', 'lam', 'con', 'nhi', 'a', //
    'nhiem', 'vu', 'buoc', 'biet', 'chua',
  };

  static String? _subtasksOf(_Asked asked, List<TaskModel> tasks) {
    final phrase = _subtaskPhrase.firstMatch(asked.folded);
    // "Việc còn lại" không phải "việc con".
    if (phrase == null ||
        asked.slice(phrase).contains('còn') ||
        _findVerb.hasMatch(asked.folded) ||
        !(asked.isQuestion || _listVerb.hasMatch(asked.folded))) {
      return null;
    }
    final rest = asked.copy()..blank(phrase);
    final onlyOpen = rest.take(_notDone) != null;
    final onlyDone = !onlyOpen && rest.take(_done) != null;
    final query = rest.without(_subtaskFiller);

    final List<TaskModel> found;
    if (query.isEmpty) {
      found = tasks
          .where((t) => !t.isCompleted && t.subtasks.isNotEmpty)
          .toList();
      if (found.isEmpty) {
        return 'Chưa có công việc nào có việc con.';
      }
    } else {
      found = tasks.where((t) {
        final title = VietnameseWords(t.title).words;
        return _hasPhrase(title, query) ||
            _hasPhrase(asked.words, title) ||
            _hasAll(title, query);
      }).toList();
      if (found.isEmpty) {
        return null;
      }
    }
    _openFirst(found);

    final buffer = StringBuffer();
    var shown = 0;
    for (final task in found) {
      final items = task.subtasks
          .where((s) => onlyOpen ? !s.isDone : !onlyDone || s.isDone)
          .toList();
      if (query.isEmpty && items.isEmpty) {
        continue;
      }
      if (shown == _maxResults) {
        break;
      }
      buffer.write(shown == 0 ? '' : '\n');
      shown++;
      if (task.subtasks.isEmpty) {
        buffer.write('"${task.title}" chưa có việc con nào.');
        continue;
      }
      final done = task.subtasks.where((s) => s.isDone).length;
      buffer.write(
        '"${task.title}" có ${task.subtasks.length} việc con, đã xong $done:',
      );
      if (items.isEmpty) {
        buffer.write(
          onlyOpen ? '\n  Không còn việc con nào.' : '\n  Chưa xong cái nào.',
        );
      }
      for (final item in items) {
        buffer.write('\n  ${_subtaskLine(item)}');
      }
    }
    return shown == 0
        ? (onlyDone
              ? 'Chưa xong việc con nào.'
              : 'Không còn việc con nào chưa xong.')
        : buffer.toString();
  }

  static String _subtaskLine(SubTask item) =>
      '${item.isDone ? '✓' : '○'} ${item.title}';

  // ---------------------------------------------------------------- Nội dung

  /// "Tìm hiểu", "tìm gặp" là việc cần làm, không phải lệnh tìm.
  static final _findVerb = RegExp(
    r'^(?:(?:hay|giup|cho|ho|toi|minh|em|ban|oi) )*'
    r'(?:tim kiem|tra cuu|tim(?! (?:hieu|gap)\b))(?: |$)',
  );
  static final _findFiller = RegExp(
    r'^(?:(?:giup|cho|ho|xem|lai|ra|toi|minh|em|cac|nhung|cong viec|viec con|viec|'
    r'lich|noi dung|ghi chu|co ten|co chu|ten la|ten|co|la|nao|'
    r'lien quan (?:den|toi)) )+',
  );
  static final _whichTask = RegExp(
    r'^(?:(?:tim|xem|co) )?(?:nhung |cac )?(?:cong )?viec nao '
    r'(?:(?:co|dang) )?(chua|co|lien quan (?:den|toi)|noi ve|ten la|ten|nhac (?:den|toi))'
    r' (?:chu |noi dung |viec con |ghi chu )?',
  );
  static final _inWhichTask = RegExp(
    r' (?:nam )?(?:o|trong|thuoc)(?: trong)? (?:cong )?viec nao\b.*$',
  );
  static final _tail = RegExp(
    r'(?: (?:o dau|khong|ko|chua|nhe|nha|di|vay|voi|a|nhi))+$',
  );

  /// "Việc nào có hạn gần nhất?" hỏi về hạn, không phải tìm chữ "hạn".
  static final _aboutUrgency = RegExp(
    r'\b(?:han|deadline|uu tien|gap|quan trong|tre|xong|som|muon)\b',
  );

  static String? _contentQuery(_Asked asked) {
    final verb = _findVerb.firstMatch(asked.folded);
    if (verb == null) {
      return null;
    }
    // "Tim đập nhanh" là trái tim.
    if (asked.slice(verb).trim().endsWith('tim') && asked.hasMarks) {
      return null;
    }
    final rest = asked.from(verb.end);
    final filler = _findFiller.firstMatch('${rest.folded} ');
    final query = filler == null
        ? rest
        : rest.from(filler.end.clamp(0, rest.folded.length));
    final text = query.cut(_inWhichTask).cut(_tail).raw.trim();
    return text.isEmpty ? null : text;
  }

  static String? _byContent(_Asked asked, List<TaskModel> tasks, DateTime now) {
    var query = _contentQuery(asked);
    if (query == null) {
      final which = _whichTask.firstMatch(asked.folded);
      final inside = _inWhichTask.firstMatch(asked.folded);
      if (which != null && which.group(1) == 'chua') {
        // "Việc nào chưa xong": chưa, không phải chứa.
        final word = asked.raw.substring(which.start, which.end);
        if (!word.contains('chứa')) {
          return null;
        }
      }
      query = which != null
          ? asked.from(which.end).cut(_tail).raw.trim()
          : inside != null
          ? asked.cut(_inWhichTask).raw.trim()
          : null;
      if (query == null ||
          query.isEmpty ||
          _aboutUrgency.hasMatch(foldVietnamese(query))) {
        return null;
      }
    }

    // Thử nguyên câu trước: tên việc có thể chứa chữ "sáng", "tối", "thứ 7".
    final whole = _find(VietnameseWords(query).words, tasks);
    if (whole.isNotEmpty) {
      return _contentAnswer(query, whole);
    }
    final rest = _Asked(query);
    final when = _When.take(rest, now);
    final words = rest.without(const {});
    if (when == null || words.isEmpty || words.every(_generic.contains)) {
      return null;
    }
    final found = _find(words, tasks);
    if (found.isEmpty) {
      return null;
    }
    final inTime = found.where((m) => when.covers(m.task)).toList();
    final name = words.join(' ');
    return inTime.isEmpty
        ? 'Không có việc khớp "$name" ${when.label}. Việc khớp vào lúc khác:\n'
              '${_matchLines(found)}'
        : _contentAnswer(name, inTime);
  }

  static String _contentAnswer(String query, List<_Match> found) =>
      'Có ${found.length} việc khớp "$query":\n${_matchLines(found)}';

  static List<_Match> _find(List<String> query, List<TaskModel> tasks) {
    if (query.isEmpty) {
      return const [];
    }
    for (final test in [_hasPhrase, _hasAll]) {
      final found = <_Match>[];
      for (final task in tasks) {
        final subtasks = task.subtasks
            .where((s) => test(VietnameseWords(s.title).words, query))
            .toList();
        final inNote = test(VietnameseWords(task.note).words, query);
        if (subtasks.isNotEmpty ||
            inNote ||
            test(VietnameseWords(task.title).words, query)) {
          found.add(_Match(task, subtasks, inNote));
        }
      }
      if (found.isNotEmpty) {
        return found..sort((a, b) => _compare(a.task, b.task));
      }
    }
    return const [];
  }

  static String _matchLines(List<_Match> found) {
    final lines = <String>[];
    for (final match in found.take(_maxResults)) {
      final task = match.task;
      final due = task.dueDate;
      lines.add(
        '- ${task.title} '
        '(${due == null ? 'chưa có ngày giờ' : _dayAndTime(task)}'
        '${task.isCompleted ? ', đã xong' : ''})',
      );
      for (final item in match.subtasks) {
        lines.add(
          '   Việc con: ${item.title} (${item.isDone ? 'đã xong' : 'chưa xong'})',
        );
      }
      if (match.inNote) {
        final note = task.note.replaceAll(RegExp(r'\s+'), ' ').trim();
        lines.add(
          '   Ghi chú: ${note.length > 80 ? '${note.substring(0, 80)}…' : note}',
        );
      }
    }
    if (found.length > _maxResults) {
      lines.add('Và ${found.length - _maxResults} việc khác.');
    }
    return lines.join('\n');
  }

  // ------------------------------------------------------------ Buổi hoặc giờ

  static final _listStart = RegExp(
    r'^(?:lich|xem|liet ke|tim|cac viec|nhung viec|viec|cong viec|kiem tra)\b',
  );

  /// Từ không cho biết đang nói việc nào. Còn từ khác ("chiều nay ăn gì") thì
  /// không phải câu hỏi lịch.
  static const _generic = {
    'co', 'gi', 'viec', 'cong', 'lam', 'nao', 'khong', 'ko', 'toi', 'minh', //
    'em', 'la', 'lich', 'hen', 'can', 'phai', 'nhung', 'cac', 'xem', 'tim', //
    'kiem', 'tra', 'cho', 'giup', 'vao', 'luc', 'trong', 'buoi', 'khoang', //
    'thi', 'ban', 'ranh', 'may', 'bao', 'nhieu', 'con', 'nua', 'vay', 'nhi', //
    'a', 'di', 'duoc', 'het', 'liet', 'ke', 'sap', 'ma', 'biet', 'voi', 'ca', //
    'tat', 'moi', 'dang', 'da', 'chua', 'hay', 'nhe', 'the', 'trinh', 'hoach',
  };

  static String? _byTime(_Asked asked, List<TaskModel> tasks, DateTime now) {
    final searching = _findVerb.hasMatch(asked.folded);
    if (!asked.isQuestion && !searching && !_listStart.hasMatch(asked.folded)) {
      return null;
    }
    final rest = asked.copy();
    final when = _When.take(rest, now);
    if (when == null ||
        (!when.hasTime && !searching) ||
        !rest.without(const {}).every((w) => _generic.contains(_fold(w)))) {
      return null;
    }
    var shown = when;
    var found = tasks.where(shown.covers).toList();
    // "3h có gì?" không nói buổi: 3 giờ sáng không có thì xem 15 giờ.
    final later = when.afternoon;
    if (found.isEmpty && later != null) {
      shown = later;
      found = tasks.where(later.covers).toList();
    }
    final open = found.where((t) => !t.isCompleted).toList()..sort(_compare);
    final done = found.length - open.length;
    final label = shown.label[0].toUpperCase() + shown.label.substring(1);
    if (open.isEmpty) {
      return done == 0
          ? '$label không có việc nào.'
          : '$label không còn việc nào, đã xong $done việc.';
    }
    return [
      '$label có ${open.length} việc:',
      for (final task in open.take(_maxListed))
        '- ${shown.isOneDay ? _time(task) : '${_dayAndTime(task)}:'} '
            '${task.title}',
      if (open.length > _maxListed) 'Và ${open.length - _maxListed} việc khác.',
    ].join('\n');
  }

  // ------------------------------------------------------------------ Tiện ích

  static String _fold(String word) => foldVietnamese(word);

  /// Gõ không dấu thì khớp chữ có dấu và ngược lại; cả hai đều có dấu thì phải
  /// đúng dấu ("tạp" không phải "tập").
  static bool _same(String a, String b) {
    if (a == b) {
      return true;
    }
    final foldedA = _fold(a);
    final foldedB = _fold(b);
    return foldedA == foldedB && (foldedA == a || foldedB == b);
  }

  static bool _hasPhrase(List<String> text, List<String> phrase) {
    if (phrase.isEmpty) {
      return false;
    }
    for (var i = 0; i + phrase.length <= text.length; i++) {
      var j = 0;
      while (j < phrase.length && _same(text[i + j], phrase[j])) {
        j++;
      }
      if (j == phrase.length) {
        return true;
      }
    }
    return false;
  }

  static bool _hasAll(List<String> text, List<String> words) =>
      words.isNotEmpty && words.every((w) => text.any((t) => _same(t, w)));

  static void _openFirst(List<TaskModel> tasks) => tasks.sort(_compare);

  /// Việc chưa xong đứng trước, rồi theo hạn; không có hạn thì đứng cuối.
  static int _compare(TaskModel a, TaskModel b) {
    if (a.isCompleted != b.isCompleted) {
      return a.isCompleted ? 1 : -1;
    }
    final first = a.dueDate;
    final second = b.dueDate;
    if (first == null || second == null) {
      return first == second ? 0 : (first == null ? 1 : -1);
    }
    return first.compareTo(second);
  }

  static String _time(TaskModel task) {
    final time = TaskAssistant.timeOf(task.dueDate!);
    return time.isEmpty ? 'Trong ngày:' : time;
  }

  static String _dayAndTime(TaskModel task) {
    final due = task.dueDate!;
    final time = TaskAssistant.timeOf(due);
    return '${_dayName(due)}${time.isEmpty ? '' : ' $time'}';
  }

  static String _dayName(DateTime day) =>
      '${TaskAssistant.weekdays[day.weekday - 1]} ${_date(day)}';

  static String _date(DateTime day) =>
      '${day.day.toString().padLeft(2, '0')}/'
      '${day.month.toString().padLeft(2, '0')}';
}

class _Match {
  const _Match(this.task, this.subtasks, this.inNote);

  final TaskModel task;
  final List<SubTask> subtasks;
  final bool inNote;
}

/// Câu hỏi ở hai dạng dài bằng nhau: [raw] có dấu và [folded] không dấu, để tìm
/// theo dạng không dấu rồi xem lại dấu ở đúng chỗ đó.
class _Asked {
  _Asked(String question)
    : this._(
        question
            .toLowerCase()
            .replaceAll(RegExp(r'["“”‘’,;!.]+(?=\s|$)|["“”‘’]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
      );

  _Asked._(String text)
    : isQuestion =
          text.contains('?') ||
          RegExp(
            r'\b(?:gi|nao|may|bao nhieu)\b|\b(?:khong|ko)$',
          ).hasMatch(foldVietnamese(text)),
      raw = text.replaceAll('?', ' ').trimRight() {
    folded = _foldKeepingLength(raw);
  }

  final bool isQuestion;
  String raw;
  late String folded;

  bool get hasMarks => raw != folded;
  List<String> get words => VietnameseWords(raw).words;

  static String _foldKeepingLength(String text) => [
    for (final char in text.split('')) char == ' ' ? ' ' : foldVietnamese(char),
  ].join();

  _Asked copy() => _Asked._(raw);
  _Asked from(int start) => _Asked._(raw.substring(start));
  String slice(RegExpMatch match) => raw.substring(match.start, match.end);

  /// Bỏ phần khớp [pattern] trở đi.
  _Asked cut(RegExp pattern) {
    final match = pattern.firstMatch(folded);
    return match == null ? this : _Asked._(raw.substring(0, match.start));
  }

  void blank(RegExpMatch match) {
    final gap = ' ' * (match.end - match.start);
    raw = raw.replaceRange(match.start, match.end, gap);
    folded = folded.replaceRange(match.start, match.end, gap);
  }

  /// Lấy cụm đầu tiên khớp [pattern] ra khỏi câu. [where] xem lại phần có dấu.
  RegExpMatch? take(RegExp pattern, [bool Function(RegExpMatch)? where]) {
    for (final match in pattern.allMatches(folded)) {
      if (where == null || where(match)) {
        blank(match);
        return match;
      }
    }
    return null;
  }

  List<String> without(Set<String> filler) => [
    for (final word in words)
      if (!filler.contains(foldVietnamese(word))) word,
  ];
}

/// Khoảng thời gian một câu hỏi tới: những ngày nào, giờ nào trong ngày.
class _When {
  const _When({
    required this.from,
    required this.days,
    required this.dayLabel,
    this.start = 0,
    this.end = _dayMinutes,
    this.timeLabel = '',
    this.vague = false,
  });

  static const _dayMinutes = 24 * 60;

  final DateTime from;
  final int days;
  final String dayLabel;

  /// Phút trong ngày. [end] lớn hơn 24 giờ khi kéo sang rạng sáng hôm sau.
  final int start;
  final int end;
  final String timeLabel;

  /// Giờ không nói buổi: "3h" có thể là 3 giờ chiều.
  final bool vague;

  bool get hasTime => timeLabel.isNotEmpty;
  bool get isOneDay => days == 1;
  String get label => hasTime ? '$timeLabel $dayLabel' : dayLabel;

  _When? get afternoon => !vague || end > _dayMinutes / 2 + 60
      ? null
      : _When(
          from: from,
          days: days,
          dayLabel: dayLabel,
          start: start + 720,
          end: end + 720,
          timeLabel: _clockLabel(start + 720, end + 720, _isMoment),
        );

  bool get _isMoment => timeLabel.startsWith('lúc');

  /// Việc bắt đầu trong khoảng này, hoặc đang diễn ra khi khoảng này bắt đầu.
  bool covers(TaskModel task) {
    final due = task.dueDate;
    if (due == null) {
      return false;
    }
    final until = task.endAt;
    for (var i = 0; i < days; i++) {
      final open = DateTime(from.year, from.month, from.day + i, 0, start);
      final close = DateTime(from.year, from.month, from.day + i, 0, end);
      if (due.isBefore(open)
          ? until != null && until.isAfter(open)
          : due.isBefore(close)) {
        return true;
      }
    }
    return false;
  }

  /// Đọc và bỏ phần thời gian khỏi [text]. `null` khi câu không nói thời gian.
  static _When? take(_Asked text, DateTime now) {
    final time = _takeTime(text);
    final day = _takeDay(text, now, hasTime: time != null);
    if (time == null && day == null) {
      return null;
    }
    final today = DateTime(now.year, now.month, now.day);
    final scope = day ?? (from: today, days: 1, label: 'hôm nay');
    return _When(
      from: scope.from,
      days: scope.days,
      dayLabel: scope.label,
      start: time?.start ?? 0,
      end: time?.end ?? _dayMinutes,
      timeLabel: time?.label ?? '',
      vague: time?.vague ?? false,
    );
  }

  // Giờ.

  static const _numbers = {
    'mot': 1, 'hai': 2, 'ba': 3, 'bon': 4, 'nam': 5, 'sau': 6, 'bay': 7, //
    'tam': 8, 'chin': 9, 'muoi': 10, 'muoi mot': 11, 'muoi hai': 12,
  };
  static const _hour =
      r'(?:(\d{1,2})(?:\s*(?:h|g|gio)\s*(\d{2}|ruoi)?(?!\w)|:(\d{2}))'
      r'|(muoi mot|muoi hai|mot|hai|ba|bon|nam|sau|bay|tam|chin|muoi) gio( ruoi)?)';
  static const _part = r'(?:\s*(sang|trua|chieu|toi|dem|khuya)(?!\w))?';
  static final _range = RegExp(
    '(?<!\\w)(?:(?:tu|khoang) )?(?:$_hour|(\\d{1,2}))$_part'
    '\\s*(?:den|toi|-|–)\\s*$_hour$_part',
  );
  static final _clock = RegExp(
    '(?<!\\w)(?:(sau|tu|truoc) )?(?:luc |khoang )?$_hour$_part',
  );
  static final _period = RegExp(
    r'(?<!\w)(?:(cac|nhung|moi) )?(?:buoi )?(sang|trua|chieu|toi|dem|khuya)(?!\w)',
  );
  static const _periodMarks = {
    'sang': 'sáng', 'trua': 'trưa', 'chieu': 'chiều', 'toi': 'tối', //
    'dem': 'đêm', 'khuya': 'khuya',
  };
  static const _periodHours = {
    'sang': (5, 11), 'trua': (11, 13), 'chieu': (13, 18), 'toi': (18, 24), //
    'dem': (22, 29), 'khuya': (22, 29),
  };

  static ({int start, int end, String label, bool vague})? _takeTime(
    _Asked text,
  ) {
    // "tới 5h" là "đến 5h", "tối nay" là buổi tối.
    final range = text.take(_range, (m) => !text.slice(m).contains('tôi'));
    if (range != null) {
      final outer = _takePeriod(text)?.group(2);
      final endPart = range.group(13) ?? range.group(7) ?? outer;
      final startPart = range.group(7) ?? endPart;
      final from = range.group(6) != null
          ? int.parse(range.group(6)!) * 60
          : _minutes(range, 1);
      var start = _shift(from, startPart);
      var end = _shift(_minutes(range, 8), endPart);
      // "Từ 9h đến 2h chiều": 9 giờ sáng, không phải 21 giờ.
      if (start >= end && range.group(7) == null && from < end) {
        start = from;
      }
      if (end <= start) {
        end += end + 720 > start ? 720 : _dayMinutes;
      }
      return (
        start: start,
        end: end,
        label: _clockLabel(start, end, false),
        vague: endPart == null,
      );
    }

    final clock = text.take(_clock, (m) {
      final word = m.group(5);
      // "Sau giờ làm" không phải 6 giờ.
      return word != 'sau' || !text.hasMarks || text.slice(m).contains('sáu');
    });
    if (clock != null) {
      final part = clock.group(7) ?? _takePeriod(text)?.group(2);
      final at = _shift(_minutes(clock, 2), part);
      final side = clock.group(1);
      final (start, end) = switch (side) {
        'truoc' => (0, at),
        'sau' || 'tu' => (at, _dayMinutes > at ? _dayMinutes : at + 60),
        _ => (at, at + (at % 60 == 0 ? 60 : 30)),
      };
      return (
        start: start,
        end: end,
        label: switch (side) {
          'truoc' => 'trước ${_hhmm(at)}',
          'sau' || 'tu' => '${side == 'tu' ? 'từ' : 'sau'} ${_hhmm(at)}',
          _ => 'lúc ${_hhmm(at)}',
        },
        vague: part == null && side == null,
      );
    }

    final period = _takePeriod(text);
    if (period == null) {
      return null;
    }
    final (from, to) = _periodHours[period.group(2)]!;
    return (
      start: from * 60,
      end: to * 60,
      label:
          '${period.group(1) == null ? 'buổi' : 'các buổi'} '
          '${_periodMarks[period.group(2)]}',
      vague: false,
    );
  }

  /// "toi", "sang", "dem" gõ không dấu trùng "tôi", "sang", "đem", nên chỉ nhận
  /// khi đi sau "buổi" hoặc trước ngày.
  static RegExpMatch? _takePeriod(_Asked text) => text.take(_period, (m) {
    final typed = text.slice(m);
    final part = m.group(2)!;
    if (typed.endsWith(_periodMarks[part]!)) {
      return true;
    }
    if (!typed.endsWith(part)) {
      return false;
    }
    return part == 'trua' ||
        part == 'chieu' ||
        typed.contains('buoi') ||
        typed.contains('buổi') ||
        RegExp(
          r'^ (?:nay|mai|hom|ngay|thu \w+|chu nhat|cn|\d)\b',
        ).hasMatch(text.folded.substring(m.end));
  });

  static int _minutes(RegExpMatch match, int at) {
    final word = match.group(at + 3);
    if (word != null) {
      return _numbers[word]! * 60 + (match.group(at + 4) == null ? 0 : 30);
    }
    final minute = match.group(at + 1) ?? match.group(at + 2);
    return int.parse(match.group(at)!) * 60 +
        (minute == 'ruoi' ? 30 : int.parse(minute ?? '0'));
  }

  static int _shift(int minutes, String? part) {
    final hour = minutes ~/ 60;
    return switch (part) {
      'chieu' || 'toi' when hour < 12 => minutes + 720,
      'trua' when hour <= 2 => minutes + 720,
      'dem' || 'khuya' when hour >= 7 && hour <= 12 => minutes + 720,
      'sang' when hour == 12 => minutes - 720,
      _ => minutes,
    };
  }

  static String _hhmm(int minutes) =>
      '${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  static String _clockLabel(int start, int end, bool moment) =>
      moment ? 'lúc ${_hhmm(start)}' : 'từ ${_hhmm(start)} đến ${_hhmm(end)}';

  // Ngày.

  static final _week = RegExp(
    r'(?<!\w)(cuoi )?tuan (nay|sau|toi)(?!\w)|(?<!\w)cuoi tuan(?!\w)',
  );
  static final _nextDays = RegExp(
    r'(?<!\w)(\d{1,2}|may|hai|ba|bon|nam|sau|bay) ngay (?:toi|nua|tiep theo|tiep)(?!\w)',
  );
  static final _named = RegExp(
    r'(?<!\w)(?:(?:ngay |hom )?(?:thu (?:[2-7]|hai|ba|tu|nam|sau|bay)|chu nhat|cn)'
    r'(?: (?:tuan (?:nay|sau|toi)|nay|sau|toi))?|ngay kia|ngay mot|'
    r'(?:ngay )?\d{1,2}/\d{1,2}(?:/\d{4})?|(?:ngay )?\d{1,2} thang \d{1,2}|'
    r'ngay \d{1,2})(?!\w)',
  );
  static final _near = RegExp(
    r'(?<!\w)(hom nay|ngay mai|hom qua|nay|mai|qua)(?!\w)',
  );
  static const _nearMarks = {'hôm nay', 'ngày mai', 'hôm qua', 'nay', 'mai'};

  static ({DateTime from, int days, String label})? _takeDay(
    _Asked text,
    DateTime now, {
    required bool hasTime,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime plus(int days) =>
        DateTime(today.year, today.month, today.day + days);
    String span(DateTime from, int days) =>
        '(${TaskSearch._date(from)} đến '
        '${TaskSearch._date(DateTime(from.year, from.month, from.day + days - 1))})';

    // Thứ mấy đứng trước tuần: "thứ 7 tuần sau" là một ngày.
    final named = text.take(_named);
    if (named != null) {
      final day = TaskAssistant.dayIn(named.group(0)!, now);
      return day == null
          ? null
          : (from: day, days: 1, label: TaskSearch._dayName(day));
    }
    final week = text.take(_week);
    if (week != null) {
      final weekend = week.group(0)!.startsWith('cuoi');
      final next = week.group(2) == 'sau' || week.group(2) == 'toi';
      final monday = plus(1 - today.weekday + (next ? 7 : 0));
      final from = weekend
          ? DateTime(monday.year, monday.month, monday.day + 5)
          : monday;
      final days = weekend ? 2 : 7;
      return (
        from: from,
        days: days,
        label:
            '${weekend ? 'cuối ' : ''}tuần ${next ? 'sau' : 'này'} '
            '${span(from, days)}',
      );
    }
    final next = text.take(_nextDays);
    if (next != null) {
      final word = next.group(1)!;
      final days = word == 'may'
          ? 3
          : (int.tryParse(word) ?? _numbers[word]!).clamp(1, 31);
      return (from: today, days: days, label: 'trong $days ngày tới');
    }
    // "Nay", "mai" một mình chỉ là ngày khi đã nói buổi hoặc giờ ("chiều nay").
    final near = text.take(_near, (m) {
      final typed = text.slice(m);
      return (hasTime || typed.contains(' ')) &&
          (_nearMarks.contains(typed) || typed == m.group(0)) &&
          typed != 'qua';
    });
    return switch (near?.group(1)) {
      'hom nay' || 'nay' => (from: today, days: 1, label: 'hôm nay'),
      'ngay mai' || 'mai' => (from: plus(1), days: 1, label: 'ngày mai'),
      'hom qua' => (from: plus(-1), days: 1, label: 'hôm qua'),
      _ => null,
    };
  }
}
