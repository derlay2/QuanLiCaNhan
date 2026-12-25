import '../models/task_model.dart';
import 'urgency_words.dart';

enum PriorityStatus { overdue, dueSoon, normal }

class PriorityAlgorithm {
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

    if (UrgencyWords.hasUrgentWord(task.title)) {
      score += 30;
    }

    return score;
  }
}
