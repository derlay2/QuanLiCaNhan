import 'package:flutter/material.dart';

import '../services/undo.dart';
import '../theme/app_theme.dart';

/// Đủ lâu để đọc câu báo rồi bấm kịp.
const undoDuration = Duration(seconds: 8);

/// Báo [message] ở đáy màn hình, kèm nút "Hoàn tác". [onUndone] chạy sau khi dữ
/// liệu đã trở lại; người gọi tự kiểm tra `mounted`.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndo(
  ScaffoldMessengerState messenger,
  String message,
  Undo undo, {
  void Function()? onUndone,
}) {
  messenger.clearSnackBars();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: undoDuration,
      persist: false,
      action: SnackBarAction(
        label: 'Hoàn tác',
        onPressed: () async {
          if (await undo.run()) {
            onUndone?.call();
          }
        },
      ),
    ),
  );
}

/// Dòng "Đã xóa ... Hoàn tác" nằm ngay trong nội dung, dùng ở bảng trượt (che
/// mất thông báo ở đáy màn hình) và ở form chưa lưu.
class UndoRow extends StatelessWidget {
  const UndoRow({required this.message, required this.onUndo, super.key});

  final String message;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppTheme.mutedText(context)),
        ),
      ),
      TextButton(onPressed: onUndo, child: const Text('Hoàn tác')),
    ],
  );
}
