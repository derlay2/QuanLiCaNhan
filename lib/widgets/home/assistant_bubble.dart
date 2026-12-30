import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../hide_on_keyboard.dart';

/// Nút tròn "Trợ lý" ở góc dưới bên phải. Bấm vào thì khung chat bung ra từ
/// chính nút đó, đóng lại thì thu về nút.
///
/// Khung chat chỉ bị ẩn chứ không bị hủy khi đóng, nên đoạn chat vẫn còn khi mở
/// lại. Vì vậy phần này là một lớp phủ trong màn hình chính, không phải hộp
/// thoại riêng.
class AssistantBubble extends StatefulWidget {
  const AssistantBubble({
    required this.open,
    required this.onOpenChanged,
    required this.chat,
    required this.child,
    this.showButton = true,
    super.key,
  });

  final bool open;
  final ValueChanged<bool> onOpenChanged;
  final Widget chat;

  /// Màn hình nằm phía sau.
  final Widget child;
  final bool showButton;

  @override
  State<AssistantBubble> createState() => _AssistantBubbleState();
}

class _AssistantBubbleState extends State<AssistantBubble>
    with SingleTickerProviderStateMixin {
  static const _panelMargin = 8.0;
  static const _buttonMargin = 16.0;
  static const _buttonSize = 56.0;

  /// Khoảng cách từ góc dưới phải của khung tới tâm nút: điểm khung bung ra.
  static const _center = _buttonMargin + _buttonSize / 2 - _panelMargin;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 220),
    value: widget.open ? 1 : 0,
  );
  late final Animation<double> _growth = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.2),
  );
  late bool _everOpened = widget.open;

  @override
  void didUpdateWidget(AssistantBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) {
      return;
    }
    if (widget.open) {
      _everOpened = true;
      _controller.forward();
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + _panelMargin;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (_everOpened)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, panel) => Offstage(
                offstage: _controller.isDismissed,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        key: const ValueKey('assistant-barrier'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onOpenChanged(false),
                        child: ColoredBox(
                          color: Colors.black.withValues(
                            alpha: 0.45 * _controller.value,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: top,
                      left: _panelMargin,
                      right: _panelMargin,
                      bottom: _panelMargin,
                      child: Opacity(
                        opacity: _opacity.value,
                        child: Transform.scale(
                          scale: 0.08 + 0.92 * _growth.value,
                          alignment: Alignment.bottomRight,
                          origin: const Offset(-_center, -_center),
                          child: panel,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              child: RepaintBoundary(
                child: Material(
                  color: AppTheme.pageBackground(context),
                  elevation: 12,
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  child: widget.chat,
                ),
              ),
            ),
          ),
        if (widget.showButton)
          Positioned(
            right: _buttonMargin,
            bottom: _buttonMargin,
            child: HideOnKeyboard(
              child: IgnorePointer(
                ignoring: widget.open,
                child: ScaleTransition(
                  scale: ReverseAnimation(_growth),
                  child: FloatingActionButton(
                    heroTag: 'assistant_fab',
                    tooltip: 'Trợ lý',
                    shape: const CircleBorder(),
                    onPressed: () => widget.onOpenChanged(true),
                    backgroundColor: AppTheme.accent(context),
                    foregroundColor: AppTheme.onAccent(context),
                    child: const Icon(Icons.auto_awesome_rounded),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
