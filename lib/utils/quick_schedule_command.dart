import '../models/task_model.dart';
import 'task_options.dart';
import 'vietnamese_text.dart';
import 'voice_task_parser.dart';

enum QuickScheduleAction { add, move, cancel, invalid }

class QuickScheduleCommand {
  const QuickScheduleCommand({
    required this.action,
    this.title,
    this.dueDate,
    this.endAt,
    this.dueDates = const [],
    this.recurrence = TaskRecurrence.none,
    this.warning,
    this.candidates = const [],
    this.error,
  });

  final QuickScheduleAction action;
  final String? title;
  final DateTime? dueDate;
  final DateTime? endAt;

  /// Mọi ngày khi câu nói nhiều thứ, rỗng khi chỉ có một ngày.
  final List<DateTime> dueDates;
  final TaskRecurrence recurrence;

  /// Phần thời gian chưa hiểu được, để báo người dùng trước khi xác nhận.
  final String? warning;
  final List<TaskModel> candidates;
  final String? error;

  bool get isValid => action != QuickScheduleAction.invalid;
}

class QuickScheduleCommandParser {
  QuickScheduleCommandParser._();

  static final _addPrefix = RegExp(
    r'^(?:thêm|them|tạo|tao)\s+',
    caseSensitive: false,
  );
  static final _cancelPrefix = RegExp(
    r'^(?:hủy|huỷ|huy|xóa|xoá|xoa)\s+',
    caseSensitive: false,
  );
  static const _moveVerb = r'^(?:dời|doi|đổi|chuyển|chuyen)\s+';
  static final _moveCommand = RegExp(
    '$_moveVerb(.+?)\\s+(?:sang|qua)\\s+(.+)\$',
    caseSensitive: false,
  );

  /// Chỉ xét khi câu không có "sang". Không nhận "toi" gõ thiếu dấu, vì có thể
  /// là "tối".
  static final _moveUntil = RegExp(
    '$_moveVerb(.+?)\\s+(?:tới|đến|den|thành|thanh|vào|vao)\\s+(.+)\$',
    caseSensitive: false,
  );

  static final _moneyTransfer = RegExp(
    r'^(?:chuyển|chuyen|đổi|doi)\s+(?:khoản|khoan|tiền|tien)(?=\s|$)',
    caseSensitive: false,
  );

  static RegExpMatch? _moveMatch(String command) =>
      _moneyTransfer.hasMatch(command)
      ? null
      : _moveCommand.firstMatch(command) ?? _moveUntil.firstMatch(command);

  /// Câu có đủ dạng "dời ... sang ...". "Chuyển nhà", "đổi dầu xe" và "chuyển
  /// khoản cho mẹ" thì không phải.
  static bool isMove(String input) => _moveMatch(input.trim()) != null;

  static QuickScheduleCommand parse(
    String input,
    List<TaskModel> tasks, {
    DateTime? now,
  }) {
    final command = input.trim();
    if (command.isEmpty) {
      return _invalid('Nhập lệnh thêm, dời hoặc hủy công việc.');
    }

    final addMatch = _addPrefix.firstMatch(command);
    if (addMatch != null) {
      final parsed = VoiceTaskParser.parse(
        command.substring(addMatch.end),
        now: now,
      );
      if (parsed.title.trim().isEmpty) {
        return _invalid('Chưa nhận ra tên công việc cần thêm.');
      }
      return QuickScheduleCommand(
        action: QuickScheduleAction.add,
        title: parsed.title,
        dueDate: parsed.dueDate,
        endAt: parsed.endAt,
        dueDates: parsed.dueDates,
        recurrence: parsed.recurrence ?? TaskRecurrence.none,
        warning: parsed.warning,
      );
    }

    final moveMatch = _moveMatch(command);
    if (moveMatch != null) {
      final destination = VoiceTaskParser.parse(moveMatch.group(2)!, now: now);
      if (destination.dueDate == null) {
        return _invalid(
          destination.warning ?? 'Chưa nhận ra ngày/giờ mới cần chuyển tới.',
        );
      }
      return _matchTasks(
        action: QuickScheduleAction.move,
        source: moveMatch.group(1)!,
        tasks: tasks,
        dueDate: destination.dueDate,
        endAt: destination.endAt,
        now: now,
        warning: destination.dueDates.length > 1
            ? 'Một việc chỉ dời được sang một ngày, đang lấy ngày gần nhất.'
            : destination.warning,
      );
    }

    final cancelMatch = _cancelPrefix.firstMatch(command);
    if (cancelMatch != null) {
      return _matchTasks(
        action: QuickScheduleAction.cancel,
        source: command.substring(cancelMatch.end),
        tasks: tasks,
      );
    }

    return _invalid(
      'Dùng “Thêm …”, “Dời [tên việc] sang …” hoặc “Hủy [tên việc]”.',
    );
  }

  /// Hạn mới khi dời [task] sang [due]. Câu chỉ nói ngày thì bộ đọc câu đặt
  /// 23:59; khi đó giữ giờ cũ của việc, trừ khi giờ đó hôm nay đã qua.
  static DateTime? movedDue(TaskModel task, DateTime? due, {DateTime? now}) {
    final old = task.dueDate;
    if (due == null || old == null || due.hour != 23 || due.minute != 59) {
      return due;
    }
    final kept = DateTime(due.year, due.month, due.day, old.hour, old.minute);
    return kept.isBefore(now ?? DateTime.now()) ? due : kept;
  }

  static QuickScheduleCommand _matchTasks({
    required QuickScheduleAction action,
    required String source,
    required List<TaskModel> tasks,
    DateTime? dueDate,
    DateTime? endAt,
    DateTime? now,
    String? warning,
  }) {
    final open = tasks.where((task) => !task.isCompleted).toList();
    // Khớp cả tên việc trước, để "hủy họp" không hỏi lại khi có việc tên "Họp".
    final sourceWords = _wordsOf(source);
    final exact = open
        .where((task) => _wordsOf(task.title) == sourceWords)
        .toList();
    final normalizedSource = _fold(source);
    var matches = exact.isNotEmpty
        ? exact
        : open.where((task) {
            final title = _fold(task.title);
            return title.length >= 3 &&
                (normalizedSource.contains(title) ||
                    (normalizedSource.length >= 4 &&
                        title.contains(normalizedSource)));
          }).toList();
    if (matches.isEmpty) {
      // "Hủy họp", "hủy việc họp nhóm chiều mai": các từ nằm trong tên việc.
      matches = _byWords(source, open);
    }

    if (matches.isEmpty) {
      return _invalid('Không tìm thấy công việc phù hợp.');
    }
    return QuickScheduleCommand(
      action: action,
      dueDate: matches.length == 1
          ? movedDue(matches.single, dueDate, now: now)
          : dueDate,
      endAt: endAt,
      warning: warning,
      candidates: matches,
    );
  }

  static String _wordsOf(String text) => VietnameseWords(text).words.join(' ');

  static const _taskNouns = {'việc', 'công', 'lịch', 'cuộc', 'buổi', 'cái'};

  static List<TaskModel> _byWords(String source, List<TaskModel> tasks) {
    final wanted = VietnameseWords(
      source,
    ).words.where((word) => !_taskNouns.contains(word)).toList();
    if (wanted.isEmpty) {
      return const [];
    }
    return tasks.where((task) {
      final title = VietnameseWords(task.title);
      return wanted.every(
        (word) =>
            title.contains(word) ||
            title.words.any((own) => foldVietnamese(own) == word),
      );
    }).toList();
  }

  static QuickScheduleCommand _invalid(String error) =>
      QuickScheduleCommand(action: QuickScheduleAction.invalid, error: error);

  static String _fold(String value) => foldVietnamese(value);
}
