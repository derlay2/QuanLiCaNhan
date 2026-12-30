import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../models/task_model.dart';
import '../../theme/app_theme.dart';

/// Lịch tuần dạng bảng: cột là 7 ngày (T2 → CN), hàng là 24 giờ (0h → 24h).
///
/// - Việc được đặt đúng hàng giờ của nó; nhiều việc cùng giờ chia đều chiều ngang.
/// - Kéo công việc từ danh sách vào một ô: ô được viền sáng, vạch ngang chạy theo
///   hàng giờ đang rê tới, bản xem trước báo ngày + giờ.
/// - Chạm một thẻ để chọn, rồi kéo lên/xuống để tăng/giảm giờ của chính việc đó
///   (mỗi [rowHeight] dp là một giờ).
class WeekCalendar extends StatefulWidget {
  const WeekCalendar({
    super.key,
    required this.weekStart,
    required this.selectedDate,
    required this.tasks,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onDateSelected,
    this.onTaskDropped,
    this.onTaskMoved,
    this.onTaskCopied,
    this.onTaskDeleteRequested,
    this.onTaskHover,
    this.onTaskTimeChanged,
    this.dropAnchor = Offset.zero,
  });

  /// Thứ Hai của tuần đang xem.
  final DateTime weekStart;
  final DateTime selectedDate;
  final List<TaskModel> tasks;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final ValueChanged<DateTime> onDateSelected;

  /// Thả công việc từ danh sách vào [day] lúc [hour] giờ (0–23).
  final void Function(TaskModel task, DateTime day, int hour)? onTaskDropped;

  /// Kéo một thẻ đã có trên lịch sang ngày/giờ khác: đổi chính công việc đó.
  final void Function(TaskModel task, DateTime day, int hour)? onTaskMoved;

  /// Chép việc đã chọn (từ vùng Chép) sang ô đã chạm.
  final void Function(TaskModel task, DateTime day, int hour)? onTaskCopied;

  /// Xóa việc đã chọn (từ vùng Xóa). Bên ngoài tự hỏi xác nhận.
  final void Function(TaskModel task)? onTaskDeleteRequested;

  /// Báo khung giờ đang được rê tới (ngày kèm giờ); null khi rời khỏi lịch.
  final ValueChanged<DateTime?>? onTaskHover;

  /// Đổi giờ của chính công việc sau khi kéo thẻ lên/xuống.
  final void Function(TaskModel task, DateTime newDueDate)? onTaskTimeChanged;

  /// Độ lệch từ góc trên-trái của bản xem trước tới điểm ngón tay, để suy ra giờ.
  final Offset dropAnchor;

  static const weekdayLabels = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  /// Số giờ của một ngày trong lưới: 0h → 24h.
  static const hoursInDay = 24;

  /// Giờ mặc định khi thả công việc mà không ở trên khung giờ nào.
  static const defaultDropHour = 9;

  /// Chiều cao một giờ trong lưới (dp). Cũng là khoảng kéo tương đương một giờ khi chỉnh giờ thẻ.
  static const rowHeight = 24.0;

  /// Màu lấy từ ảnh tham chiếu.
  static const greenChip = Color(0xFF8ED97E);
  static const blueChip = Color(0xFF4AA3EE);
  static const doneChip = Color(0xFFC4E3BC);
  static const headerBlue = Color(0xFF0A84D6);

  static const _gutterWidth = 34.0;
  static const _headerHeight = 44.0;
  static const _gridHeight = hoursInDay * rowHeight;

  /// Thứ Hai của tuần chứa [date].
  static DateTime mondayOf(DateTime date) {
    final day = DateUtils.dateOnly(date);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  /// Chữ hiển thị khoảng ngày, ví dụ "28/3 – 3/4/2026".
  static String rangeLabel(DateTime weekStart) {
    final end = weekStart.add(const Duration(days: 6));
    return '${weekStart.day}/${weekStart.month} – '
        '${end.day}/${end.month}/${end.year}';
  }

  /// Giờ (0–23) tương ứng với độ cao [dy] tính từ đầu lưới.
  static int hourAt(double dy) =>
      (dy / rowHeight).floor().clamp(0, hoursInDay - 1);

  /// Vị trí y (đầu lưới) của hàng giờ [hour].
  static double yOfHour(int hour) => hour * rowHeight;

  @override
  State<WeekCalendar> createState() => _WeekCalendarState();
}

/// Vùng thả khi nhấn giữ thẻ: dời, chép, xóa.
enum _ZoneKind { move, copy, delete }

/// Hành động đang chờ: đã chọn Dời/Chép, đang chờ chạm ô đích trên lịch.
class _PendingAction {
  const _PendingAction(this.task, {required this.move});

  final TaskModel task;
  final bool move;
}

class _WeekCalendarState extends State<WeekCalendar> {
  final _gridKey = GlobalKey();

  OverlayEntry? _zoneEntry;
  TaskModel? _zoneTask;
  _PendingAction? _pending;

  /// Hành động đã chọn bằng cách giữ 1 giây trong vùng, đang chờ thả vào ô lịch (dời/chép).
  _ZoneKind? _dragMode;
  Timer? _dwellTimer;

  @override
  void dispose() {
    _dwellTimer?.cancel();
    _hideZones();
    super.dispose();
  }

  void _startDwell(_ZoneKind kind, TaskModel task) {
    if (_dwellTimer != null) return;
    _dwellTimer = Timer(const Duration(seconds: 1), () {
      _dwellTimer = null;
      _chooseZone(kind, task);
    });
  }

  void _cancelDwell() {
    _dwellTimer?.cancel();
    _dwellTimer = null;
  }

  /// Kết thúc một lần kéo: xóa trạng thái chọn hành động và banner.
  void _finishDrag() {
    if (!mounted) return;
    setState(() {
      _dragMode = null;
      _pending = null;
    });
  }

  void _showZones(TaskModel task) {
    _hideZones();
    _zoneTask = task;
    _zoneEntry = OverlayEntry(builder: (_) => _zoneLayer());
    Overlay.of(context).insert(_zoneEntry!);
  }

  void _hideZones() {
    _zoneEntry?.remove();
    _zoneEntry?.dispose();
    _zoneEntry = null;
    _zoneTask = null;
  }

  /// Giữ đủ 1 giây trong vùng: tắt lớp mờ để lịch hiện ra. Với Xóa thì xóa khi thả tay;
  /// với Dời/Chép thì thả vào ô lịch đích để thực hiện.
  void _chooseZone(_ZoneKind kind, TaskModel task) {
    _hideZones();
    setState(() {
      _dragMode = kind;
      _pending = kind == _ZoneKind.delete
          ? null
          : _PendingAction(task, move: kind == _ZoneKind.move);
    });
  }

  /// Lớp mờ phủ toàn màn hình kèm ba vùng: Dời (trái, xanh lá), Chép (phải, vàng), Xóa (dưới, đỏ).
  Widget _zoneLayer() {
    final task = _zoneTask;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: const ColoredBox(color: Color(0x44FFFFFF)),
            ),
          ),
        ),
        if (task != null)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final h = c.maxHeight;
                return Stack(
                  children: [
                    Positioned(
                      left: 12,
                      top: h * 0.3,
                      width: w * 0.35,
                      height: h * 0.4,
                      child: _zoneTarget(
                        'Dời',
                        const Color(0xFF66BB6A),
                        _ZoneKind.move,
                        task,
                        Alignment.centerLeft,
                      ),
                    ),
                    Positioned(
                      right: 12,
                      top: h * 0.3,
                      width: w * 0.35,
                      height: h * 0.4,
                      child: _zoneTarget(
                        'Chép',
                        const Color(0xFFFFCA28),
                        _ZoneKind.copy,
                        task,
                        Alignment.centerRight,
                      ),
                    ),
                    Positioned(
                      left: w * 0.2,
                      right: w * 0.2,
                      bottom: 24,
                      height: h * 0.2,
                      child: _zoneTarget(
                        'Xóa',
                        const Color(0xFFEF5350),
                        _ZoneKind.delete,
                        task,
                        Alignment.bottomCenter,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  /// Một vùng thả: ánh sáng màu mềm tỏa từ [glow]. Khi vật thể rê vào thì sáng hơn và chữ lớn hơn.
  Widget _zoneTarget(
    String label,
    Color color,
    _ZoneKind kind,
    TaskModel task,
    Alignment glow,
  ) {
    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) => details.data is _ChipDrag,
      onMove: (_) => _startDwell(kind, task),
      onLeave: (_) => _cancelDwell(),
      onAcceptWithDetails: (_) {
        _cancelDwell();
        // Thả thẳng vào Xóa thì không cần giữ đủ 1 giây: onDragEnd chạy ngay sau đây
        // sẽ đọc _dragMode và yêu cầu xóa.
        if (kind == _ZoneKind.delete) _dragMode = kind;
      },
      builder: (context, candidates, _) {
        final active = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: glow,
              radius: 1.0,
              colors: [
                color.withValues(alpha: active ? 0.9 : 0.5),
                color.withValues(alpha: 0),
              ],
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: active ? 22 : 18,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
              decoration: TextDecoration.none,
            ),
          ),
        );
      },
    );
  }

  Widget _buildPendingBanner() {
    final pending = _pending!;
    final verb = pending.move ? 'dời' : 'chép';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: WeekCalendar.headerBlue.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Thả hoặc chạm một ô trên lịch để $verb “${pending.task.title}”',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _pending = null),
            child: const Text('Hủy'),
          ),
        ],
      ),
    );
  }

  /// Chạm một ô trên lịch khi đang chờ đích: dời hoặc chép việc đã chọn vào đó.
  void _onGridTap(Offset local, double colWidth) {
    final pending = _pending;
    if (pending == null) return;
    final col = ((local.dx - WeekCalendar._gutterWidth) / colWidth).floor();
    if (col < 0 || col > 6) return;
    final hour = WeekCalendar.hourAt(local.dy);
    final day = widget.weekStart.add(Duration(days: col));
    setState(() => _pending = null);
    if (pending.move) {
      final minute = pending.task.dueDate?.minute ?? 0;
      widget.onTaskTimeChanged?.call(
        pending.task,
        DateTime(day.year, day.month, day.day, hour, minute),
      );
    } else {
      widget.onTaskCopied?.call(pending.task, day, hour);
    }
  }

  /// Ô ngày đang được rê tới khi kéo từ danh sách, và giờ tương ứng.
  int? _hoverColumn;
  int? _hoverHour;

  /// Thẻ đang được chọn, và độ kéo dọc để chỉnh giờ.
  String? _selectedId;
  String? _adjustingId;
  double _adjustStartY = 0;
  double _adjustDy = 0;

  Color _chipColor(TaskModel task) {
    if (task.isCompleted) return WeekCalendar.doneChip;
    return task.priorityLevel >= 2
        ? WeekCalendar.blueChip
        : WeekCalendar.greenChip;
  }

  String _timeLabel(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  String _hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  /// Số giờ dịch chuyển đã làm tròn khi đang kéo, giữ trong cùng một ngày.
  int _clampedDelta(TaskModel task) {
    final due = task.dueDate!;
    final steps = (_adjustDy / WeekCalendar.rowHeight).round();
    return (due.hour + steps).clamp(0, 23) - due.hour;
  }

  void _updateHover(int index, DateTime date, Offset globalPointer) {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(globalPointer);
    final hour = WeekCalendar.hourAt(local.dy);
    if (_hoverColumn == index && _hoverHour == hour) return;
    setState(() {
      _hoverColumn = index;
      _hoverHour = hour;
    });
    widget.onTaskHover?.call(DateTime(date.year, date.month, date.day, hour));
  }

  void _clearHover() {
    if (_hoverColumn == null) return;
    setState(() {
      _hoverColumn = null;
      _hoverHour = null;
    });
    widget.onTaskHover?.call(null);
  }

  /// Ghi điểm chạm xuống để đo độ kéo từ đó (trước khi vượt ngưỡng nhận kéo).
  void _onAdjustDown(DragDownDetails details) {
    _adjustStartY = details.globalPosition.dy;
  }

  void _onAdjustStart(TaskModel task) {
    setState(() {
      _selectedId = task.id;
      _adjustingId = task.id;
      _adjustDy = 0;
    });
  }

  void _onAdjustUpdate(DragUpdateDetails details) {
    setState(() => _adjustDy = details.globalPosition.dy - _adjustStartY);
  }

  void _onAdjustEnd(TaskModel task) {
    final delta = _clampedDelta(task);
    final due = task.dueDate!;
    setState(() {
      _adjustingId = null;
      _adjustDy = 0;
    });
    if (delta != 0) {
      widget.onTaskTimeChanged?.call(
        task,
        DateTime(due.year, due.month, due.day, due.hour + delta, due.minute),
      );
    }
  }

  void _onAdjustCancel() {
    setState(() {
      _adjustingId = null;
      _adjustDy = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.ink(context);
    final muted = AppTheme.mutedText(context);
    final today = DateUtils.dateOnly(DateTime.now());

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.cardBorder(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  WeekCalendar.rangeLabel(widget.weekStart),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => widget.onDateSelected(today),
                child: Text('Hôm nay', style: TextStyle(color: muted)),
              ),
              _HoverDropTarget(
                onHoverTrigger: widget.onPreviousWeek,
                child: IconButton(
                  tooltip: 'Tuần trước',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onPreviousWeek,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ),
              _HoverDropTarget(
                onHoverTrigger: widget.onNextWeek,
                child: IconButton(
                  tooltip: 'Tuần sau',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onNextWeek,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_pending != null) _buildPendingBanner(),
          LayoutBuilder(
            builder: (context, constraints) {
              final colWidth =
                  (constraints.maxWidth - WeekCalendar._gutterWidth) / 7;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildHeaderRow(context, colWidth, today),
                  SizedBox(
                    width: constraints.maxWidth,
                    height: WeekCalendar._gridHeight,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapUp: (d) => _onGridTap(d.localPosition, colWidth),
                      child: _buildGrid(
                        context,
                        colWidth,
                        constraints.maxWidth,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Hàng tiêu đề: tên thứ + ngày của 7 cột.
  Widget _buildHeaderRow(
    BuildContext context,
    double colWidth,
    DateTime today,
  ) {
    return Row(
      children: [
        const SizedBox(width: WeekCalendar._gutterWidth),
        for (var i = 0; i < 7; i++)
          SizedBox(width: colWidth, child: _buildDayHeader(context, i, today)),
      ],
    );
  }

  Widget _buildDayHeader(BuildContext context, int index, DateTime today) {
    final date = widget.weekStart.add(Duration(days: index));
    final isToday = DateUtils.isSameDay(date, today);
    final isSelected = DateUtils.isSameDay(date, widget.selectedDate);
    final ink = AppTheme.ink(context);
    final muted = AppTheme.mutedText(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: _HoverDropTarget(
        onHoverTrigger: () => widget.onDateSelected(date),
        onDrop: (data) => _routeDrop(
          data,
          date,
          data is _ChipDrag
              ? (data.task.dueDate?.hour ?? WeekCalendar.defaultDropHour)
              : WeekCalendar.defaultDropHour,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => widget.onDateSelected(date),
          child: Container(
            height: WeekCalendar._headerHeight,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday
                  ? WeekCalendar.headerBlue
                  : isSelected
                  ? AppTheme.accentTint(context)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            // Cỡ chữ máy đặt lớn thì co lại vừa ô, không xuống dòng.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    WeekCalendar.weekdayLabels[index],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isToday ? Colors.white : muted,
                    ),
                  ),
                  Text(
                    '${date.day}/${date.month}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isToday ? Colors.white : ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lưới 24 giờ: nhãn giờ bên trái, đường kẻ theo giờ, vùng thả cho 7 ngày và các thẻ việc.
  Widget _buildGrid(BuildContext context, double colWidth, double totalWidth) {
    final muted = AppTheme.mutedText(context);
    final gridLeft = WeekCalendar._gutterWidth;

    return Stack(
      key: _gridKey,
      children: [
        for (var h = 0; h < WeekCalendar.hoursInDay; h++)
          Positioned(
            left: 0,
            right: 0,
            top: WeekCalendar.yOfHour(h),
            height: WeekCalendar.rowHeight,
            child: Row(
              children: [
                SizedBox(
                  width: WeekCalendar._gutterWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      '${h}h',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 9, color: muted),
                    ),
                  ),
                ),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppTheme.cardBorder(context)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (var i = 0; i < 7; i++)
          Positioned(
            left: gridLeft + i * colWidth,
            top: 0,
            width: colWidth,
            height: WeekCalendar._gridHeight,
            child: _buildDayTarget(context, i),
          ),
        ..._buildChips(context, colWidth, gridLeft),
      ],
    );
  }

  /// Thả vào một ô/ngày: thẻ lưới được chuyển sang đó (giữ phút), còn việc từ
  /// danh sách thì tạo bản sao.
  void _routeDrop(Object data, DateTime day, int hour) {
    if (data is _ChipDrag) {
      final mode = _dragMode;
      // Xóa được xử lý khi thả tay (onDragEnd), nên ở đây bỏ qua.
      if (mode == _ZoneKind.delete) {
        return;
      }
      if (mode == _ZoneKind.move || mode == _ZoneKind.copy) {
        final task = data.task;
        _finishDrag();
        if (mode == _ZoneKind.move) {
          final minute = task.dueDate?.minute ?? 0;
          widget.onTaskTimeChanged?.call(
            task,
            DateTime(day.year, day.month, day.day, hour, minute),
          );
        } else {
          widget.onTaskCopied?.call(task, day, hour);
        }
        return;
      }
      widget.onTaskMoved?.call(data.task, day, hour);
    } else if (data is TaskModel) {
      widget.onTaskDropped?.call(data, day, hour);
    }
  }

  Widget _buildDayTarget(BuildContext context, int index) {
    final date = widget.weekStart.add(Duration(days: index));
    if (widget.onTaskDropped == null) {
      return const SizedBox.shrink();
    }

    return DragTarget<Object>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (details) =>
          _updateHover(index, date, details.offset + widget.dropAnchor),
      onLeave: (_) => _clearHover(),
      onAcceptWithDetails: (details) {
        final hour = _hoverColumn == index && _hoverHour != null
            ? _hoverHour!
            : WeekCalendar.defaultDropHour;
        _clearHover();
        _routeDrop(details.data, date, hour);
      },
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty && _hoverColumn == index;
        if (!hovering) return const SizedBox.expand();
        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: WeekCalendar.headerBlue, width: 2),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: WeekCalendar.yOfHour(_hoverHour!),
              child: _HourMarker(label: _hourLabel(_hoverHour!)),
            ),
          ],
        );
      },
    );
  }

  /// Đặt mỗi việc vào đúng ô (ngày, giờ). Nhiều việc cùng giờ chia đều chiều ngang.
  List<Widget> _buildChips(
    BuildContext context,
    double colWidth,
    double gridLeft,
  ) {
    final chips = <Widget>[];
    for (var i = 0; i < 7; i++) {
      final date = widget.weekStart.add(Duration(days: i));
      final dayTasks = widget.tasks
          .where(
            (task) =>
                task.dueDate != null && DateUtils.isSameDay(task.dueDate, date),
          )
          .toList();
      final byHour = <int, List<TaskModel>>{};
      for (final task in dayTasks) {
        byHour.putIfAbsent(task.dueDate!.hour, () => []).add(task);
      }
      for (final entry in byHour.entries) {
        final group = entry.value;
        final laneWidth = colWidth / group.length;
        for (var lane = 0; lane < group.length; lane++) {
          final task = group[lane];
          chips.add(
            _buildChip(
              context,
              task,
              left: gridLeft + i * colWidth + lane * laneWidth,
              width: laneWidth,
            ),
          );
        }
      }
    }
    return chips;
  }

  /// Thẻ việc: chạm để chọn, kéo dọc để đổi giờ. Khi đang chỉnh, thẻ dịch theo giờ mới.
  Widget _buildChip(
    BuildContext context,
    TaskModel task, {
    required double left,
    required double width,
  }) {
    final adjusting = _adjustingId == task.id;
    final selected = _selectedId == task.id;
    final due = task.dueDate!;
    final shownHour = adjusting ? due.hour + _clampedDelta(task) : due.hour;
    final top =
        WeekCalendar.yOfHour(shownHour) +
        due.minute / 60 * WeekCalendar.rowHeight;

    return Positioned(
      left: left + 1,
      top: top + 1,
      width: width - 2,
      height: WeekCalendar.rowHeight - 2,
      child: LongPressDraggable<_ChipDrag>(
        data: _ChipDrag(task),
        onDragStarted: () => _showZones(task),
        onDragEnd: (_) {
          _hideZones();
          _cancelDwell();
          final mode = _dragMode;
          _finishDrag();
          if (mode == _ZoneKind.delete) {
            widget.onTaskDeleteRequested?.call(task);
          }
        },
        onDraggableCanceled: (_, _) {
          _hideZones();
          _cancelDwell();
          _finishDrag();
        },
        // Cùng điểm neo với bản xem trước khi kéo từ danh sách, để tính giờ thả đúng.
        dragAnchorStrategy: (d, c, p) => widget.dropAnchor,
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            width: 120,
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: WeekCalendar.headerBlue,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.3,
          child: Container(
            decoration: BoxDecoration(
              color: _chipColor(task),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _selectedId = task.id),
          onVerticalDragDown: _onAdjustDown,
          onVerticalDragStart: (_) => _onAdjustStart(task),
          onVerticalDragUpdate: _onAdjustUpdate,
          onVerticalDragEnd: (_) => _onAdjustEnd(task),
          onVerticalDragCancel: _onAdjustCancel,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: adjusting ? WeekCalendar.headerBlue : _chipColor(task),
              borderRadius: BorderRadius.circular(4),
              border: selected
                  ? Border.all(color: WeekCalendar.headerBlue, width: 2)
                  : null,
            ),
            child: Text(
              adjusting
                  ? '${_hourLabel(shownHour)} ${task.title}'
                  : '${_timeLabel(due)} ${task.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9,
                height: 1.1,
                fontWeight: adjusting ? FontWeight.w800 : FontWeight.w500,
                color: adjusting ? Colors.white : Colors.black87,
                decoration: task.isCompleted
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Vùng nhận thả cho mũi tên tuần và tiêu đề ngày. Khi rê công việc vào và giữ
/// khoảng 450 ms, gọi [onHoverTrigger] một lần (chuyển tuần / chọn ngày).
/// Thả đúng vùng này thì gọi [onDrop] nếu có.
class _HoverDropTarget extends StatefulWidget {
  const _HoverDropTarget({
    required this.onHoverTrigger,
    required this.child,
    this.onDrop,
  });

  final VoidCallback onHoverTrigger;
  final void Function(Object data)? onDrop;
  final Widget child;
  static const _delay = Duration(milliseconds: 450);

  @override
  State<_HoverDropTarget> createState() => _HoverDropTargetState();
}

class _HoverDropTargetState extends State<_HoverDropTarget> {
  Timer? _timer;
  bool _fired = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _enter() {
    if (_fired || _timer != null) return;
    _timer = Timer(_HoverDropTarget._delay, () {
      _timer = null;
      _fired = true;
      widget.onHoverTrigger();
    });
  }

  void _leave() {
    _timer?.cancel();
    _timer = null;
    _fired = false;
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<Object>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (_) => _enter(),
      onLeave: (_) => _leave(),
      onAcceptWithDetails: (details) {
        _leave();
        widget.onDrop?.call(details.data);
      },
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: hovering
                ? Border.all(color: WeekCalendar.headerBlue, width: 2)
                : null,
          ),
          child: widget.child,
        );
      },
    );
  }
}

/// Dữ liệu khi kéo một thẻ trên lưới (khác với việc kéo từ danh sách).
class _ChipDrag {
  const _ChipDrag(this.task);

  final TaskModel task;
}

/// Công tắc Tháng | Tuần. Khi đang kéo công việc, rê qua nút nào thì lịch đổi
/// sang chế độ đó ngay, không cần thả.
class CalendarViewToggle extends StatelessWidget {
  const CalendarViewToggle({
    super.key,
    required this.weekMode,
    required this.onChanged,
  });

  final bool weekMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.cardBorder(context)),
      ),
      child: Row(
        children: [
          _segment(context, 'Tháng', !weekMode, false),
          _segment(context, 'Tuần', weekMode, true),
        ],
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    String label,
    bool selected,
    bool value,
  ) {
    return Expanded(
      child: DragTarget<Object>(
        onWillAcceptWithDetails: (_) => true,
        // Rê qua nút nào thì chuyển sang chế độ đó; parent tự bỏ qua nếu không đổi.
        onMove: (_) => onChanged(value),
        onAcceptWithDetails: (_) => onChanged(value),
        builder: (context, candidates, _) {
          final highlight = selected || candidates.isNotEmpty;
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: highlight ? AppTheme.accentTint(context) : null,
                borderRadius: BorderRadius.circular(16),
                border: candidates.isNotEmpty
                    ? Border.all(color: WeekCalendar.headerBlue, width: 2)
                    : null,
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: AppTheme.ink(context),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Vạch ngang và nhãn giờ hiển thị khi đang kéo qua một ô.
class _HourMarker extends StatelessWidget {
  const _HourMarker({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(
            color: WeekCalendar.headerBlue,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        Expanded(child: Container(height: 2, color: WeekCalendar.headerBlue)),
      ],
    );
  }
}
