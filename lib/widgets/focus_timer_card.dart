import 'package:flutter/material.dart';

import '../services/focus_session.dart';
import '../services/focus_timer_controller.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';

/// Thẻ bộ đếm Pomodoro: làm việc theo pha, nghỉ ngắn xen kẽ, và tùy chọn chặn
/// thông báo bằng chế độ "Không làm phiền".
class FocusTimerCard extends StatefulWidget {
  const FocusTimerCard({super.key});

  static const _workOptions = [15, 25, 50];
  static const _restOptions = [5, 10];

  @override
  State<FocusTimerCard> createState() => _FocusTimerCardState();
}

class _FocusTimerCardState extends State<FocusTimerCard> {
  final _controller = FocusTimerController.instance;
  bool _hasDndAccess = false;

  @override
  void initState() {
    super.initState();
    _refreshDndAccess();
  }

  Future<void> _refreshDndAccess() async {
    final granted = await _controller.hasDndAccess();
    if (mounted) setState(() => _hasDndAccess = granted);
  }

  String _format(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _setWork(int minutes) async {
    await SettingsService.setFocusWorkMinutes(minutes);
    _controller.applyDurations();
  }

  Future<void> _setRest(int minutes) async {
    await SettingsService.setFocusRestMinutes(minutes);
    _controller.applyDurations();
  }

  Future<void> _setBlockNotifications(bool enabled) async {
    await SettingsService.setFocusBlockNotifications(enabled);
    if (enabled) await _refreshDndAccess();
    _controller.applyDurations();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final session = _controller.session;
        final isWork = session.phase == FocusPhase.work;
        final total = session.phaseTotalSeconds;
        final progress = total == 0
            ? 0.0
            : 1 - session.remainingSeconds / total;
        final blockOn = SettingsService.focusBlockNotifications;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardColor(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.cardBorder(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, color: AppTheme.accent(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Chế độ tập trung',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ),
                  Text(
                    isWork ? 'Làm việc' : 'Nghỉ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isWork
                          ? AppTheme.accent(context)
                          : AppTheme.mutedText(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  _format(session.remainingSeconds),
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: AppTheme.ink(context),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _controller.running
                        ? _controller.pause
                        : _controller.start,
                    icon: Icon(
                      _controller.running
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(_controller.running ? 'Tạm dừng' : 'Bắt đầu'),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Chuyển pha',
                    onPressed: _controller.skip,
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                  IconButton(
                    tooltip: 'Đặt lại',
                    onPressed: _controller.reset,
                    icon: const Icon(Icons.restart_alt_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Đã hoàn thành ${session.completedWorkPhases} phiên làm việc',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.mutedText(context),
                ),
              ),
              // Thẻ có nền riêng; thiếu Material thì bấm không thấy hiệu ứng.
              Material(
                type: MaterialType.transparency,
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: Text(
                    'Cài đặt',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  children: [
                    _chipRow(
                      context,
                      label: 'Làm việc (phút)',
                      options: FocusTimerCard._workOptions,
                      selected: SettingsService.focusWorkMinutes,
                      onSelected: _setWork,
                    ),
                    const SizedBox(height: 8),
                    _chipRow(
                      context,
                      label: 'Nghỉ (phút)',
                      options: FocusTimerCard._restOptions,
                      selected: SettingsService.focusRestMinutes,
                      onSelected: _setRest,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Chặn thông báo khi làm việc'),
                      subtitle: Text(
                        blockOn && !_hasDndAccess
                            ? 'Cần cấp quyền Không làm phiền để chặn thông báo.'
                            : 'Bật chế độ Không làm phiền trong pha làm việc.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.mutedText(context),
                        ),
                      ),
                      value: blockOn,
                      onChanged: _setBlockNotifications,
                    ),
                    if (blockOn && !_hasDndAccess)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: () async {
                            await _controller.openDndAccessSettings();
                            await _refreshDndAccess();
                          },
                          child: const Text('Cấp quyền Không làm phiền'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _chipRow(
    BuildContext context, {
    required String label,
    required List<int> options,
    required int selected,
    required ValueChanged<int> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label, style: TextStyle(color: AppTheme.mutedText(context))),
        for (final minutes in options)
          ChoiceChip(
            label: Text('$minutes'),
            selected: selected == minutes,
            onSelected: _controller.running ? null : (_) => onSelected(minutes),
          ),
      ],
    );
  }
}
