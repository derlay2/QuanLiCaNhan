import 'package:flutter/material.dart';

import '../services/local_assistant_llm.dart';

/// Hỏi trước khi tải model trợ lý. Trả về `true` khi model đã có trên máy hoặc
/// người dùng đồng ý tải.
Future<bool> confirmModelDownload(BuildContext context) async {
  if (!await LocalAssistantLlm.needsDownload()) {
    return true;
  }
  if (!context.mounted) {
    return false;
  }
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Tải trợ lý trên máy?'),
      content: const Text(
        'Câu hỏi này cần mô hình ngôn ngữ chạy trên máy. Tệp nặng khoảng '
        '1,1 GB và chỉ tải một lần. Nên dùng Wi-Fi để không tốn dữ liệu di '
        'động.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Để sau'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Tải về'),
        ),
      ],
    ),
  );
  return accepted ?? false;
}
