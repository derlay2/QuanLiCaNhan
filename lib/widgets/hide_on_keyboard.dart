import 'package:flutter/material.dart';

/// Ẩn [child] khi bàn phím đang mở, để nút nổi không che ô nhập và nút gửi.
///
/// Các tab nằm trong Scaffold của RootScreen, nơi đã trừ chiều cao bàn phím
/// khỏi MediaQuery. Vì vậy phải hỏi thẳng cửa sổ hệ thống.
class HideOnKeyboard extends StatefulWidget {
  const HideOnKeyboard({super.key, required this.child});

  final Widget child;

  @override
  State<HideOnKeyboard> createState() => _HideOnKeyboardState();
}

class _HideOnKeyboardState extends State<HideOnKeyboard>
    with WidgetsBindingObserver {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _open = View.of(context).viewInsets.bottom > 0;
  }

  @override
  void didChangeMetrics() {
    final open = View.of(context).viewInsets.bottom > 0;
    if (open != _open) setState(() => _open = open);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _open ? const SizedBox.shrink() : widget.child;
}
