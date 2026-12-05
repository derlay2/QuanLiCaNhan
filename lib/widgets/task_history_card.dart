import 'package:flutter/material.dart';

import '../models/task_model.dart';

/// Định dạng `dd/MM/yyyy HH:mm` dùng cho hạn chót và lịch sử công việc.
String formatTaskDateTime(DateTime dateTime) {
  final d = dateTime.day.toString().padLeft(2, '0');
  final m = dateTime.month.toString().padLeft(2, '0');
  final y = dateTime.year.toString();
  final hour = dateTime.hour.toString().padLeft(2, '0');
  final minute = dateTime.minute.toString().padLeft(2, '0');
  return '$d/$m/$y $hour:$minute';
}

/// Danh sách các lần chỉnh sửa của một công việc, mới nhất lên đầu.
class TaskHistoryCard extends StatelessWidget {
  const TaskHistoryCard({super.key, required this.task});

  final TaskModel task;

  @override
  Widget build(BuildContext context) {
    final entries = task.history.reversed.toList();
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: ExpansionTile(
        leading: const Icon(Icons.history_rounded),
        title: const Text(
          'Lịch sử chỉnh sửa',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: task.completedAt == null
            ? null
            : Text('Hoàn thành lúc ${formatTaskDateTime(task.completedAt!)}'),
        children: entries
            .map(
              (entry) => ListTile(
                dense: true,
                title: Text(entry.description),
                subtitle: Text(formatTaskDateTime(entry.at)),
              ),
            )
            .toList(),
      ),
    );
  }
}
