import 'package:flutter/material.dart';

import '../ai/suggestion.dart';
import '../ai/suggestion_actions.dart';
import '../ai/suggestion_feedback.dart';
import '../services/settings_service.dart';
import '../services/undo.dart';
import 'undo_bar.dart';

/// Thẻ "Gợi ý cho bạn" với nút Áp dụng / Bỏ qua cho từng gợi ý.
class SuggestionPanel extends StatefulWidget {
  const SuggestionPanel({required this.suggestions, super.key});

  /// Toàn bộ gợi ý từ HabitEngine; panel tự lọc theo phản hồi đã có.
  final List<Suggestion> suggestions;

  @override
  State<SuggestionPanel> createState() => _SuggestionPanelState();
}

class _SuggestionPanelState extends State<SuggestionPanel> {
  final Set<String> _busy = {};

  Future<void> _apply(Suggestion suggestion) async {
    setState(() => _busy.add(suggestion.id));
    try {
      final action = suggestion.action;
      final before = await SuggestionFeedback.snapshot(suggestion);
      final undo = action == null
          ? Undo(() async {})
          : await applySuggestionAction(action);
      await SuggestionFeedback.accept(suggestion);
      _offerUndo(
        action == null ? 'Đã ẩn gợi ý' : 'Đã áp dụng gợi ý',
        undo.and(() => SuggestionFeedback.restore(before)),
      );
    } finally {
      if (mounted) {
        setState(() => _busy.remove(suggestion.id));
      }
    }
  }

  Future<void> _dismiss(Suggestion suggestion) async {
    final before = await SuggestionFeedback.snapshot(suggestion);
    await SuggestionFeedback.dismiss(suggestion);
    _offerUndo(
      'Đã bỏ qua gợi ý',
      Undo(() => SuggestionFeedback.restore(before)),
    );
  }

  void _offerUndo(String message, Undo undo) {
    if (!mounted) {
      return;
    }
    setState(() {});
    showUndo(
      ScaffoldMessenger.of(context),
      message,
      undo,
      onUndone: () {
        if (mounted) {
          setState(() {});
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!SettingsService.smartSuggestions) {
      return const SizedBox.shrink();
    }
    final visible = SuggestionFeedback.visible(widget.suggestions);
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: Color(0xFF176B87),
                ),
                SizedBox(width: 6),
                Text(
                  'Gợi ý cho bạn',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF176B87),
                  ),
                ),
              ],
            ),
          ),
          for (final suggestion in visible)
            _SuggestionCard(
              suggestion: suggestion,
              busy: _busy.contains(suggestion.id),
              onApply: () => _apply(suggestion),
              onDismiss: () => _dismiss(suggestion),
            ),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.busy,
    required this.onApply,
    required this.onDismiss,
  });

  final Suggestion suggestion;
  final bool busy;
  final VoidCallback onApply;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final color = suggestion.color;
    final hasAction = suggestion.action != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(suggestion.icon, size: 20, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        suggestion.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        suggestion.message,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : onDismiss,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey.shade600,
                  ),
                  child: const Text('Bỏ qua'),
                ),
                const SizedBox(width: 4),
                if (hasAction)
                  FilledButton.tonal(
                    onPressed: busy ? null : onApply,
                    style: FilledButton.styleFrom(
                      foregroundColor: color,
                      backgroundColor: color.withValues(alpha: 0.12),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(suggestion.actionLabel ?? 'Áp dụng'),
                  )
                else
                  TextButton(
                    onPressed: onApply,
                    style: TextButton.styleFrom(foregroundColor: color),
                    child: const Text('Đã hiểu'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
