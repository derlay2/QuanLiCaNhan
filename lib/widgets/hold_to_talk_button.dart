import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/speech_service.dart';
import '../utils/app_log.dart';

enum _TalkState { idle, listening, processing }

/// Nút "nhấn giữ để nói": giữ để ghi âm, thả tay để nhập kết quả.
///
/// [onPartial] nhận câu đang nhận diện dở để hiển thị trực tiếp;
/// [onFinished] nhận câu hoàn chỉnh sau khi thả tay (không gọi nếu rỗng).
class HoldToTalkButton extends StatefulWidget {
  const HoldToTalkButton({
    required this.onFinished,
    this.onPartial,
    this.compact = false,
    this.idleLabel = 'Nhấn giữ để nói',
    super.key,
  });

  final void Function(String text) onFinished;
  final void Function(String text)? onPartial;

  /// `true`: nút tròn nhỏ chỉ có biểu tượng micro.
  final bool compact;
  final String idleLabel;

  @override
  State<HoldToTalkButton> createState() => _HoldToTalkButtonState();
}

class _HoldToTalkButtonState extends State<HoldToTalkButton>
    with SingleTickerProviderStateMixin {
  static const _accent = Color(0xFF176B87);
  static const _recording = Color(0xFFC64B3C);
  // Nhả tay sớm hơn mức này coi như bấm nhầm, chỉ hiện hướng dẫn.
  static const _minHold = Duration(milliseconds: 350);

  final SpeechService _speech = SpeechService();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  _TalkState _state = _TalkState.idle;
  String _text = '';
  DateTime? _pressedAt;
  bool _pointerDown = false;
  Completer<void>? _finalResult;

  @override
  void dispose() {
    _pulse.dispose();
    _speech.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _start() async {
    if (_state != _TalkState.idle) {
      return;
    }
    _pointerDown = true;
    _pressedAt = DateTime.now();
    _text = '';
    _finalResult = Completer<void>();

    final ready = await _speech.initialize();
    if (!mounted) {
      return;
    }
    if (!ready) {
      _pointerDown = false;
      _showMessage('Không thể dùng micro. Hãy cấp quyền ghi âm cho ứng dụng.');
      return;
    }
    // Người dùng đã thả tay trong lúc micro đang khởi động.
    if (!_pointerDown) {
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _state = _TalkState.listening);
    _pulse.repeat(reverse: true);
    try {
      await _speech.startListening(
        // Giữ tay thì cứ nghe, chỉ dừng khi thả hoặc im lặng quá lâu.
        listenFor: const Duration(minutes: 1),
        pauseFor: const Duration(seconds: 10),
        onResult: (text, isFinal) {
          if (!mounted) {
            return;
          }
          if (text.isNotEmpty) {
            setState(() => _text = text);
            widget.onPartial?.call(text);
          }
          if (isFinal && !(_finalResult?.isCompleted ?? true)) {
            _finalResult!.complete();
          }
        },
      );
    } catch (error, stackTrace) {
      AppLog.error('hold_to_talk_button', error, stackTrace);
      _reset();
      _showMessage('Không thể bắt đầu ghi âm');
    }
  }

  Future<void> _stop() async {
    _pointerDown = false;
    if (_state != _TalkState.listening) {
      return;
    }

    final heldFor = DateTime.now().difference(_pressedAt ?? DateTime.now());
    setState(() => _state = _TalkState.processing);
    _pulse.stop();
    await _speech.stopListening();

    // Chờ kết quả cuối cùng một chút sau khi dừng ghi âm.
    final pending = _finalResult;
    if (pending != null && !pending.isCompleted) {
      await pending.future.timeout(
        const Duration(milliseconds: 1500),
        onTimeout: () {},
      );
    }
    if (!mounted) {
      return;
    }

    final text = _text.trim();
    _reset();
    if (text.isNotEmpty) {
      HapticFeedback.lightImpact();
      widget.onFinished(text);
    } else if (heldFor < _minHold) {
      _showMessage('Nhấn và giữ nút micro trong lúc nói, thả ra để nhập');
    } else {
      _showMessage('Không nghe rõ, hãy thử lại');
    }
  }

  void _reset() {
    _pulse.stop();
    _pulse.value = 0;
    if (mounted) {
      setState(() => _state = _TalkState.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listener nhận sự kiện chạm thô nên vẫn bắt được lúc thả tay kể cả khi
    // ngón tay trượt ra ngoài nút hay trang đang cuộn.
    return Listener(
      onPointerDown: (_) => _start(),
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: widget.compact ? _buildCompact() : _buildWide(),
    );
  }

  Widget _buildCompact() {
    final listening = _state == _TalkState.listening;
    return Tooltip(
      message: widget.idleLabel,
      child: ScaleTransition(
        scale: Tween(begin: 1.0, end: 1.18).animate(_pulse),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: listening ? _recording : _accent.withValues(alpha: 0.1),
          ),
          child: _state == _TalkState.processing
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  Icons.mic_rounded,
                  color: listening ? Colors.white : _accent,
                ),
        ),
      ),
    );
  }

  Widget _buildWide() {
    final listening = _state == _TalkState.listening;
    final color = listening ? _recording : _accent;
    final label = switch (_state) {
      _TalkState.idle => widget.idleLabel,
      _TalkState.listening =>
        _text.isEmpty ? 'Đang nghe... thả tay để nhập' : _text,
      _TalkState.processing => 'Đang xử lý...',
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: listening ? _recording.withValues(alpha: 0.08) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: listening ? 2 : 1),
      ),
      child: Row(
        children: [
          ScaleTransition(
            scale: Tween(begin: 1.0, end: 1.25).animate(_pulse),
            child: _state == _TalkState.processing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.mic_rounded, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontStyle: listening && _text.isNotEmpty
                    ? FontStyle.italic
                    : FontStyle.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
