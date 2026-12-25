import 'package:flutter/material.dart';

import '../ai/task_breakdown.dart';
import '../services/local_assistant_llm.dart';
import '../utils/app_log.dart';
import '../utils/vietnamese_text.dart';
import 'model_download_dialog.dart';

/// Nhờ trợ lý trên máy chia nhỏ việc. Trả về các bước người dùng đã chọn, hoặc
/// `null` khi đóng lại.
Future<List<String>?> showTaskBreakdown(
  BuildContext context, {
  required String title,
  required String note,
}) async {
  if (!await confirmModelDownload(context) || !context.mounted) {
    return null;
  }
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _TaskBreakdownSheet(
      missingMarks: !hasVietnameseMarks(title),
      steps: LocalAssistantLlm.replyAll(
        TaskBreakdown.promptFor(title, note),
        instruction: TaskBreakdown.instruction,
        temperature: TaskBreakdown.temperature,
      ).then((raw) => TaskBreakdown.parse(raw, title: title, note: note)),
    ),
  );
}

class _TaskBreakdownSheet extends StatefulWidget {
  const _TaskBreakdownSheet({required this.steps, required this.missingMarks});

  final Future<List<String>> steps;

  /// Tên việc gõ không dấu: mô hình ngôn ngữ rất hay hiểu sai.
  final bool missingMarks;

  @override
  State<_TaskBreakdownSheet> createState() => _TaskBreakdownSheetState();
}

class _TaskBreakdownSheetState extends State<_TaskBreakdownSheet> {
  List<String>? _steps;
  final _chosen = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var steps = const <String>[];
    try {
      steps = await widget.steps;
    } catch (error, stackTrace) {
      AppLog.error('task_breakdown', error, stackTrace);
    }
    if (mounted) {
      setState(() {
        _steps = steps;
        _chosen.addAll(steps);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'AI gợi ý các bước',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (widget.missingMarks)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Tên việc đang không có dấu nên AI dễ hiểu sai. Gõ có dấu sẽ '
                  'chính xác hơn.',
                  style: TextStyle(color: Color(0xFFC64B3C)),
                ),
              ),
            if (steps == null) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              ValueListenableBuilder<int?>(
                valueListenable: LocalAssistantLlm.downloadProgress,
                builder: (_, percent, _) => Text(
                  percent == null
                      ? 'Đang suy nghĩ trên máy, có thể mất một lúc…'
                      : 'Đang tải trợ lý: $percent%',
                ),
              ),
            ] else if (steps.isEmpty)
              const Text(
                'Lần này AI chưa chia được việc này. Bạn thử ghi tên việc rõ '
                'hơn, hoặc tự thêm việc con.',
              )
            else ...[
              const Text('AI có thể sai. Bỏ chọn bước không phù hợp.'),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final step in steps)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _chosen.contains(step),
                        title: Text(step),
                        onChanged: (on) => setState(
                          () => on == true
                              ? _chosen.add(step)
                              : _chosen.remove(step),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _chosen.isEmpty
                    ? null
                    : () => Navigator.of(
                        context,
                      ).pop([...steps.where(_chosen.contains)]),
                child: Text('Thêm ${_chosen.length} việc con'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
