import '../models/task_model.dart';

enum PriorityStatus { overdue, dueSoon, normal }

class PriorityAlgorithm {
  static const _urgentKeywords = [
    'gấp',
    'gap',
    'quan trọng',
    'quan trong',
    'ngay',
    'ngày',
    'hôm nay',
    'hom nay',
    'khẩn',
    'khan',
    'khẩn cấp',
    'khan cap',
    'cần làm ngay',
    'can lam ngay',
    'ưu tiên',
    'uu tien',
    'ưu tiên cao',
    'uu tien cao',
  ];

  static PriorityStatus statusFor(TaskModel task, {DateTime? now}) {
    if (task.dueDate == null || task.isCompleted) {
      return PriorityStatus.normal;
    }

    final currentTime = now ?? DateTime.now();
    final difference = task.dueDate!.difference(currentTime);
    if (difference.isNegative) {
      return PriorityStatus.overdue;
    }
    if (difference <= const Duration(hours: 24)) {
      return PriorityStatus.dueSoon;
    }
    return PriorityStatus.normal;
  }

  static int calculatePriority(TaskModel task) {
    int score = (task.priorityLevel - 1) * 40;

    switch (statusFor(task)) {
      case PriorityStatus.overdue:
        score += 100;
      case PriorityStatus.dueSoon:
        score += 50;
      case PriorityStatus.normal:
        if (task.dueDate != null &&
            task.dueDate!.difference(DateTime.now()) <=
                const Duration(hours: 72)) {
          score += 20;
        }
    }

    final titleLower = task.title.toLowerCase();
    for (final keyword in _urgentKeywords) {
      if (titleLower.contains(keyword)) {
        score += 30;
        break;
      }
    }

    return score;
  }
}
