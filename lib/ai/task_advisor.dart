import '../models/task_model.dart';
import '../utils/priority_algorithm.dart';
import '../utils/task_options.dart';

/// Sắp xếp công việc bằng luật có sẵn của app. Thứ tự do code quyết định,
/// LLM (nếu dùng) chỉ diễn đạt lại thứ tự này.
class TaskAdvisor {
  /// Công việc chưa xong, xếp theo độ ưu tiên giảm dần, rồi theo hạn chót sớm nhất.
  static List<TaskModel> rank(List<TaskModel> tasks) {
    final open = tasks.where((task) => !task.isCompleted).toList();
    open.sort((a, b) {
      final byScore = PriorityAlgorithm.calculatePriority(
        b,
      ).compareTo(PriorityAlgorithm.calculatePriority(a));
      if (byScore != 0) {
        return byScore;
      }
      final aDue = a.dueDate;
      final bDue = b.dueDate;
      if (aDue == null || bDue == null) {
        return aDue == null ? (bDue == null ? 0 : 1) : -1;
      }
      return aDue.compareTo(bDue);
    });
    return open;
  }

  /// Chi tiết một công việc: hạn, ưu tiên và trạng thái, trong ngoặc đơn.
  static String detail(TaskModel task) {
    final due = task.dueDate == null
        ? 'không có hạn'
        : 'hạn ${_formatDue(task.dueDate!)}';
    final priority = priorityFor(task.priorityLevel).label;
    return '($due, ưu tiên $priority, ${_statusWord(task)})';
  }

  /// Danh sách đánh số, mỗi dòng có hạn, ưu tiên và trạng thái.
  static String describe(List<TaskModel> ranked) {
    final buffer = StringBuffer();
    for (var i = 0; i < ranked.length; i++) {
      buffer.writeln('${i + 1}. ${ranked[i].title} ${detail(ranked[i])}');
    }
    return buffer.toString().trimRight();
  }

  /// Lời khuyên không cần LLM: dùng khi máy không chạy được model.
  static String plainAdvice(List<TaskModel> ranked) {
    if (ranked.isEmpty) {
      return 'Bạn không có công việc nào đang chờ.';
    }
    return 'Nên làm theo thứ tự:\n${describe(ranked)}';
  }

  /// Câu để đọc bằng giọng nói, không có ký hiệu danh sách.
  static String spokenAdvice(List<TaskModel> ranked) {
    if (ranked.isEmpty) {
      return 'Bạn không có công việc nào đang chờ.';
    }
    final steps = [
      for (var i = 0; i < ranked.length; i++)
        '${i + 1}. ${ranked[i].title}, ${_statusWord(ranked[i])}',
    ];
    return 'Nên làm theo thứ tự. ${steps.join('. ')}.';
  }

  /// Lý do xếp thứ tự, tạo hoàn toàn từ luật: không dùng model nên không bịa.
  static String explain(List<TaskModel> ranked, {DateTime? now}) {
    if (ranked.isEmpty) {
      return 'Không có công việc nào đang chờ.';
    }
    final current = now ?? DateTime.now();
    final lines = [
      for (var i = 0; i < ranked.length; i++)
        '${i + 1}. ${ranked[i].title}: '
            '${_reasons(ranked[i], current).join(', ')}.',
    ];
    return lines.join('\n');
  }

  static List<String> _reasons(TaskModel task, DateTime now) {
    final reasons = <String>[];
    final due = task.dueDate;
    switch (PriorityAlgorithm.statusFor(task, now: now)) {
      case PriorityStatus.overdue:
        reasons.add('đã quá hạn ${_formatDue(due!)}');
      case PriorityStatus.dueSoon:
        reasons.add('còn ${_timeLeft(due!, now)} đến hạn ${_formatDue(due)}');
      case PriorityStatus.normal:
        reasons.add(
          due == null ? 'không có hạn chót' : 'hạn ${_formatDue(due)}',
        );
    }
    if (priorityFor(task.priorityLevel) == TaskPriority.high) {
      reasons.add('ưu tiên Cao');
    }
    return reasons;
  }

  static String _timeLeft(DateTime due, DateTime now) {
    final minutes = due.difference(now).inMinutes;
    return minutes < 60 ? '$minutes phút' : '${minutes ~/ 60} giờ';
  }

  static String _statusWord(TaskModel task) {
    return switch (PriorityAlgorithm.statusFor(task)) {
      PriorityStatus.overdue => 'quá hạn',
      PriorityStatus.dueSoon => 'sắp đến hạn',
      PriorityStatus.normal => 'bình thường',
    };
  }

  /// Prompt gửi cho LLM, trong đó thứ tự đã được tính sẵn.
  static String promptFor(List<TaskModel> ranked) {
    return 'Thứ tự công việc đã được tính sẵn:\n${describe(ranked)}\n'
        'Hãy giải thích ngắn gọn vì sao nên làm theo thứ tự này.';
  }

  static String _formatDue(DateTime due) {
    final day = due.day.toString().padLeft(2, '0');
    final month = due.month.toString().padLeft(2, '0');
    final hour = due.hour.toString().padLeft(2, '0');
    final minute = due.minute.toString().padLeft(2, '0');
    return '$day/$month $hour:$minute';
  }
}
