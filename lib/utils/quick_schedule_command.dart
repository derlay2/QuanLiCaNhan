import '../models/task_model.dart';
import 'vietnamese_text.dart';
import 'voice_task_parser.dart';

enum QuickScheduleAction { add, move, cancel, invalid }

class QuickScheduleCommand {
  const QuickScheduleCommand({
    required this.action,
    this.title,
    this.dueDate,
    this.endAt,
    this.warning,
    this.candidates = const [],
    this.error,
  });

  final QuickScheduleAction action;
  final String? title;
  final DateTime? dueDate;
  final DateTime? endAt;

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
    r'^(?:hủy|huy|xóa|xoa)\s+',
    caseSensitive: false,
  );
  static final _moveCommand = RegExp(
    r'^(?:dời|doi|chuyển|chuyen)\s+(.+?)\s+(?:sang|qua)\s+(.+)$',
    caseSensitive: false,
  );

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
        warning: parsed.warning,
      );
    }

    final moveMatch = _moveCommand.firstMatch(command);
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
        warning: destination.warning,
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

  static QuickScheduleCommand _matchTasks({
    required QuickScheduleAction action,
    required String source,
    required List<TaskModel> tasks,
    DateTime? dueDate,
    DateTime? endAt,
    String? warning,
  }) {
    final normalizedSource = _fold(source);
    final matches = tasks.where((task) {
      final title = _fold(task.title);
      return title.length >= 3 &&
          (normalizedSource.contains(title) ||
              (normalizedSource.length >= 4 &&
                  title.contains(normalizedSource)));
    }).toList();

    if (matches.isEmpty) {
      return _invalid('Không tìm thấy công việc phù hợp.');
    }
    return QuickScheduleCommand(
      action: action,
      dueDate: dueDate,
      endAt: endAt,
      warning: warning,
      candidates: matches,
    );
  }

  static QuickScheduleCommand _invalid(String error) =>
      QuickScheduleCommand(action: QuickScheduleAction.invalid, error: error);

  static String _fold(String value) => foldVietnamese(value);
}
