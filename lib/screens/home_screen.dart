import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/day_planner.dart';
import '../ai/late_risk.dart';
import '../ai/life_data.dart';
import '../ai/personal_memory.dart';
import '../ai/task_money.dart';
import '../ai/task_search.dart';
import '../ai/today_overview.dart';
import '../database/expense_db.dart';
import '../services/undo.dart';
import '../theme/app_theme.dart';
import '../database/local_db.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/home_widget_service.dart';
import '../services/auth_service.dart';
import '../services/gmail_notification_service.dart';
import '../services/settings_service.dart';
import '../services/sync_service.dart';
import '../services/vietnamese_tts.dart';
import '../utils/expense_options.dart';
import '../widgets/deadline_import_sheet.dart';
import '../widgets/fixed_costs_sheet.dart';
import '../widgets/home/assistant_bubble.dart';
import '../widgets/home/home_assistant_chat.dart';
import '../services/focus_timer_controller.dart';
import '../services/habit_repository.dart';
import '../widgets/habit_tracker_card.dart';
import '../widgets/home/home_widgets.dart';
import '../widgets/home/week_calendar.dart';
import '../widgets/record_expense_sheet.dart';
import '../widgets/task_card.dart';
import '../widgets/today_card.dart';
import '../widgets/undo_bar.dart';
import 'add_task_screen.dart';
import 'health_plan_screen.dart';
import 'settings_screen.dart';
import 'statistics_screen.dart';
import 'task_advisor_screen.dart';

enum _DeadlineFilter { all, today, upcoming, overdue, noDeadline }

enum _TaskSort { deadline, priority, newest, oldest }

class HomeScreen extends StatefulWidget {
  const HomeScreen({this.onOpenFinance, this.isActive = true, super.key});

  /// `false` khi đang ở tab khác: nút Quay lại không thuộc về màn hình này.
  final bool isActive;

  /// Chuyển sang tab Chi tiêu, do khung chính quyết định.
  final VoidCallback? onOpenFinance;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<TaskModel> _tasks = <TaskModel>[];
  int _selectedFilter = 0;
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedCalendarDate = DateUtils.dateOnly(DateTime.now());

  /// `true` để xem lịch theo tuần thay vì lịch tháng.
  bool _calendarWeekMode = false;
  final _searchController = TextEditingController();
  final _tts = VietnameseTts();
  _DeadlineFilter _deadlineFilter = _DeadlineFilter.all;
  _TaskSort _taskSort = _TaskSort.deadline;

  /// Số phút rảnh đang chọn để lọc việc nhỏ. `null` nghĩa là không lọc.
  int? _freeMinutes;

  List<TaskModel> get _visibleTasks {
    final visibleTasks = _tasks.where((task) {
      final matchesSearch = TaskSearch.matches(task, _searchController.text);
      final matchesStatus = switch (_selectedFilter) {
        1 => !task.isCompleted,
        2 => task.isCompleted,
        _ => true,
      };
      final now = DateTime.now();
      final dueDate = task.dueDate;
      final isToday =
          dueDate != null &&
          dueDate.year == now.year &&
          dueDate.month == now.month &&
          dueDate.day == now.day;
      final isOverdue =
          !task.isCompleted && dueDate != null && dueDate.isBefore(now);
      final matchesDeadline = switch (_deadlineFilter) {
        _DeadlineFilter.all => true,
        _DeadlineFilter.today => isToday,
        _DeadlineFilter.upcoming =>
          !isOverdue && dueDate != null && dueDate.isAfter(now),
        _DeadlineFilter.overdue => isOverdue,
        _DeadlineFilter.noDeadline => task.dueDate == null,
      };
      final matchesFreeTime =
          _freeMinutes == null || DayPlanner.fitsFreeTime(task, _freeMinutes!);
      return matchesSearch &&
          matchesStatus &&
          matchesDeadline &&
          matchesFreeTime;
    }).toList();

    visibleTasks.sort((first, second) {
      switch (_taskSort) {
        case _TaskSort.deadline:
          if (first.dueDate == null && second.dueDate == null) {
            return second.createdAt.compareTo(first.createdAt);
          }
          if (first.dueDate == null) {
            return 1;
          }
          if (second.dueDate == null) {
            return -1;
          }
          return first.dueDate!.compareTo(second.dueDate!);
        case _TaskSort.newest:
          return second.createdAt.compareTo(first.createdAt);
        case _TaskSort.oldest:
          return first.createdAt.compareTo(second.createdAt);
        case _TaskSort.priority:
          final byPriority = second.priorityScore.compareTo(
            first.priorityScore,
          );
          return byPriority == 0
              ? second.createdAt.compareTo(first.createdAt)
              : byPriority;
      }
    });
    return visibleTasks;
  }

  List<TaskModel> get _selectedDayTasks =>
      _tasks
          .where(
            (task) =>
                task.dueDate != null &&
                DateUtils.isSameDay(task.dueDate, _selectedCalendarDate),
          )
          .toList()
        ..sort((first, second) => first.dueDate!.compareTo(second.dueDate!));

  void _changeMonth(int amount) {
    setState(() {
      _focusedMonth = DateTime(
        _focusedMonth.year,
        _focusedMonth.month + amount,
      );
    });
  }

  /// Chuỗi ngày liên tiếp dài nhất trong các thói quen, tính đến hôm nay.
  int _bestHabitStreak() {
    final today = DateTime.now();
    var best = 0;
    for (final habit in HabitRepository.habits.value) {
      final streak = habit.streakOn(today);
      if (streak > best) best = streak;
    }
    return best;
  }

  void _showHabitDetails() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: const HabitTrackerCard(),
        ),
      ),
    );
  }

  /// Đổi giữa lịch tháng và tuần; bỏ qua nếu chế độ không đổi (gọi liên tục khi rê chuột).
  void _setCalendarWeekMode(bool week) {
    if (week == _calendarWeekMode) return;
    setState(() => _calendarWeekMode = week);
  }

  void _changeWeek(int weeks) {
    _selectCalendarDate(_selectedCalendarDate.add(Duration(days: 7 * weeks)));
  }

  void _selectCalendarDate(DateTime date) {
    setState(() {
      _selectedCalendarDate = date;
      _focusedMonth = DateTime(date.year, date.month);
    });
  }

  @override
  void dispose() {
    LocalDb.externalChanges.removeListener(_reloadTasks);
    ExpenseDb.changes.removeListener(_refreshToday);
    _lifecycle.dispose();
    HomeWidgetService.pendingRoute.removeListener(_handleWidgetRoute);
    _searchController.dispose();
    _tts.dispose();
    _dragHoverDay.dispose();
    super.dispose();
  }

  Future<void> _speakTask(TaskModel task) async {
    final due = task.dueDate;
    final deadline = due == null
        ? 'Không có hạn chót'
        : 'Hạn chót ngày ${due.day} tháng ${due.month}, '
              'lúc ${due.hour} giờ ${due.minute}';
    final ok = await _tts.speak('${task.title}. $deadline');
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Máy chưa có giọng tiếng Việt để đọc')),
        );
    }
  }

  @override
  void initState() {
    super.initState();
    // Tải lại khi có công việc được đồng bộ từ máy khác.
    LocalDb.externalChanges.addListener(_reloadTasks);
    ExpenseDb.changes.addListener(_refreshToday);
    // Mở lại app sang ngày mới thì "hôm nay" cũng phải đổi.
    _lifecycle = AppLifecycleListener(onResume: _reloadTasks);
    // Tắt "Không làm phiền" nếu lần trước app bị đóng khi đang tập trung.
    unawaited(FocusTimerController.instance.restoreDndIfStale());
    _reloadTasks();
    // Nút trên widget có thể mở app: xử lý khi app đang chạy và khi mới khởi động.
    HomeWidgetService.pendingRoute.addListener(_handleWidgetRoute);
    HomeWidgetService.takeLaunchRoute().then((route) {
      if (route != null) {
        HomeWidgetService.pendingRoute.value = route;
      }
    });
  }

  void _handleWidgetRoute() {
    final route = HomeWidgetService.pendingRoute.value;
    if (route == null || !mounted) {
      return;
    }
    HomeWidgetService.pendingRoute.value = null;
    if (route == 'add') {
      _goToAddTask();
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: Text(
          SyncService.status.value == SyncStatus.synced
              ? 'Công việc đã được đồng bộ và sẽ có lại khi bạn đăng nhập.'
              : 'Một số thay đổi chưa được gửi lên. Chúng vẫn được giữ trên máy '
                    'này và sẽ đồng bộ khi bạn đăng nhập lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final uid = AuthService.currentUser?.uid;
      // Khi mọi thay đổi đã nằm trên máy chủ, xoá bản sao trên máy để người
      // dùng khác trên cùng thiết bị không đọc được. Dữ liệu chưa đồng bộ được giữ lại.
      if (uid != null && SyncService.status.value == SyncStatus.synced) {
        LocalDb.wipeOnSwitch(uid);
        ExpenseDb.wipeOnSwitch(uid);
      }
      await GmailNotificationService.clearOnSignOut();
      await AuthService.signOut();
    }
  }

  void _showSyncInfo() {
    final message = switch (SyncService.status.value) {
      SyncStatus.localOnly => 'Chưa đăng nhập: công việc chỉ lưu trên máy này.',
      SyncStatus.pending =>
        'Đang chờ mạng để đồng bộ. Bạn vẫn dùng ứng dụng bình thường.',
      SyncStatus.synced => 'Đã đồng bộ với tài khoản.',
      SyncStatus.error =>
        'Không đồng bộ được: ${SyncService.lastError ?? 'lỗi không xác định'}',
    };
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _reloadTasks() async {
    final tasks = await LocalDb.refreshPriorities();
    if (!mounted) {
      return;
    }
    setState(() {
      _tasks = tasks;
      _today = _computeToday();
    });
    // Chờ vẽ xong, vì màn hình báo thức có thể vừa đóng.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_askWaitingMoney()),
    );
  }

  late final AppLifecycleListener _lifecycle;
  late TodayOverview _today = _computeToday();
  LateRiskModel? _lateModel;
  Object? _lateModelKey;

  void _refreshToday() {
    if (mounted) {
      setState(() => _today = _computeToday());
    }
  }

  TodayOverview _computeToday() {
    final data = LifeData.load(_tasks);
    // Học lại mô hình trễ hạn khá tốn, nên chỉ làm khi sang ngày, khi có thêm 5
    // việc đã xong, hoặc khi người dùng bảo app học lại.
    final key = (
      DateUtils.dateOnly(data.now),
      _tasks.where((task) => task.isCompleted).length ~/ 5,
      PersonalMemory.forgottenAt(PersonalMemory.lateTopic),
    );
    if (key != _lateModelKey) {
      _lateModelKey = key;
      _lateModel = LateRiskModel.train(_tasks, data.now);
    }
    return TodayOverview.of(data, lateModel: _lateModel);
  }

  Future<void> _openHealth() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HealthPlanScreen()));
    if (mounted) {
      await _reloadTasks();
    }
  }

  Future<void> _openFixedCosts() async {
    await showFixedCostsSheet(context, _today.upcomingCosts);
    _refreshToday();
  }

  bool _isAskingMoney = false;

  /// Việc hoàn thành từ thông báo hoặc màn hình báo thức chưa được hỏi ghi tiền,
  /// nên hỏi khi người dùng quay lại trang chính.
  Future<void> _askWaitingMoney() async {
    if (_isAskingMoney) {
      return;
    }
    _isAskingMoney = true;
    try {
      for (final id in PersonalMemory.waitingForMoney()) {
        // Đang mở màn hình khác thì để lần sau.
        if (!mounted || ModalRoute.of(context)?.isCurrent == false) {
          return;
        }
        final task = LocalDb.getTask(id);
        final done = task?.completedAt;
        if (task != null &&
            task.isCompleted &&
            done != null &&
            DateTime.now().difference(done) < _askWithin) {
          final expense = await _offerExpense(task);
          if (expense != null && mounted) {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    'Đã ghi ${expense.isIncome ? 'thu' : 'chi'} '
                    '${formatMoney(expense.amount)} cho “${task.title}”',
                  ),
                ),
              );
          }
        }
        await PersonalMemory.doneAskingMoney(id);
      }
    } finally {
      _isAskingMoney = false;
    }
  }

  /// Xong lâu hơn thế này thì người dùng khó nhớ đã trả bao nhiêu.
  static const _askWithin = Duration(days: 3);

  /// Việc vừa xong có tốn tiền thì hỏi ghi luôn. Trả về khoản đã ghi.
  Future<ExpenseModel?> _offerExpense(TaskModel task) async {
    if (!SettingsService.smartSuggestions) {
      return null;
    }
    final offer = TaskMoney.suggest(task, history: ExpenseDb.getAll());
    if (offer == null) {
      return null;
    }
    final answer = await showRecordExpenseSheet(context, offer);
    final money = answer.money;
    if (money == null) {
      if (answer.declined) {
        await TaskMoney.answered(task.title, recorded: false);
      }
      return null;
    }
    final saved = await ExpenseDb.add(
      amount: money.amount!,
      isIncome: money.isIncome,
      categoryId: money.categoryId!,
      date: DateTime.now(),
      note: money.note,
    );
    await TaskMoney.answered(task.title, recorded: true);
    return saved;
  }

  void _setAssistantOpen(bool open) => setState(() => _assistantOpen = open);

  Future<void> _goToAddTask() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AddTaskScreen()));
    if (!mounted) {
      return;
    }
    await _reloadTasks();
  }

  Future<void> _goToEditTask(TaskModel task) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => AddTaskScreen(task: task)));
    if (!mounted) {
      return;
    }
    await _reloadTasks();
  }

  Future<void> _toggleCompleted(TaskModel task) async {
    final wasDone = task.isCompleted;
    await LocalDb.toggleCompleted(task.id);
    await _reloadTasks();
    if (!mounted) {
      return;
    }
    if (wasDone) {
      // Nút "Hoàn tác" của lần đánh dấu xong trước đó không còn đúng nữa.
      ScaffoldMessenger.of(context).clearSnackBars();
      return;
    }
    // Chỉ thông báo khi đánh dấu hoàn thành. Hoàn tác gọi lại đúng thao tác đó.
    HapticFeedback.lightImpact();
    final expense = await _offerExpense(task);
    if (!mounted) {
      return;
    }
    final recorded = expense == null
        ? ''
        : ', đã ghi ${expense.isIncome ? 'thu' : 'chi'} '
              '${formatMoney(expense.amount)}';
    final todayAllDone =
        _todayTasks.isNotEmpty && _todayTasks.every((t) => t.isCompleted);
    showUndo(
      ScaffoldMessenger.of(context),
      todayAllDone
          ? 'Xong hết việc hôm nay, giỏi lắm!$recorded'
          : 'Đã hoàn thành “${task.title}”$recorded',
      Undo(() async {
        await LocalDb.toggleCompleted(task.id);
        if (expense != null) {
          await ExpenseDb.delete(expense.id);
        }
        LocalDb.notifyExternalChange();
      }),
    );
  }

  /// Công việc có hạn chót trong ngày hôm nay, dùng cho thanh tiến độ.
  List<TaskModel> get _todayTasks {
    final today = DateTime.now();
    return _tasks
        .where(
          (t) => t.dueDate != null && DateUtils.isSameDay(t.dueDate, today),
        )
        .toList();
  }

  /// Tạo bản sao của [task] vào [day], giữ giờ hạn chót gốc (mặc định 09:00).
  /// Công việc gốc không đổi. Bản sao không chép việc con và tệp đính kèm.
  /// Sao chép [task] sang [day]. Nếu có [hour] thì dùng giờ đó (phút = 0),
  /// không thì giữ giờ gốc của công việc.
  Future<void> _copyTaskToDay(TaskModel task, DateTime day, {int? hour}) async {
    final source = task.dueDate;
    final dueDate = DateTime(
      day.year,
      day.month,
      day.day,
      hour ?? source?.hour ?? 9,
      hour != null ? 0 : (source?.minute ?? 0),
    );
    final copy = await LocalDb.createTask(
      title: task.title,
      dueDate: dueDate,
      categoryId: task.categoryId,
      priorityLevel: task.priorityLevel,
      recurrenceType: task.recurrenceType,
      note: task.note,
      historyDescription: 'Sao chép từ “${task.title}”',
      useAlarm: task.useAlarm,
    );
    await _reloadTasks();
    if (!mounted) {
      return;
    }
    setState(() => _selectedCalendarDate = DateUtils.dateOnly(dueDate));
    showUndo(
      ScaffoldMessenger.of(context),
      'Đã thêm “${copy.title}” vào ${dueDate.day.toString().padLeft(2, '0')}/'
      '${dueDate.month.toString().padLeft(2, '0')}/${dueDate.year}',
      Undo.createdTasks([copy.id]),
    );
  }

  /// Đổi giờ của chính công việc (kéo thẻ trên lịch tuần), không tạo bản sao.
  Future<void> _changeTaskTime(TaskModel task, DateTime newDueDate) async {
    final before = task.copy();
    await LocalDb.updateTask(id: task.id, dueDate: newDueDate);
    await _reloadTasks();
    if (!mounted) {
      return;
    }
    showUndo(
      ScaffoldMessenger.of(context),
      '“${task.title}” đổi thành '
      '${newDueDate.day.toString().padLeft(2, '0')}/'
      '${newDueDate.month.toString().padLeft(2, '0')} '
      '${newDueDate.hour.toString().padLeft(2, '0')}:'
      '${newDueDate.minute.toString().padLeft(2, '0')}',
      Undo.rescheduledTask(before),
    );
  }

  /// "Dời" ở danh sách dưới lịch: chọn ngày rồi chọn giờ mới.
  Future<void> _pickNewTime(TaskModel task) async {
    final due = task.dueDate!;
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      helpText: 'Dời sang ngày',
      initialDate: due,
      firstDate: DateTime(math.min(due.year, now.year - 1)),
      lastDate: DateTime(math.max(due.year, now.year + 5), 12, 31),
    );
    if (day == null || !mounted) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      helpText: 'Dời sang giờ',
      initialTime: TimeOfDay.fromDateTime(due),
    );
    if (time == null || !mounted) {
      return;
    }
    final when = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (when != due) {
      await _changeTaskTime(task, when);
    }
  }

  /// Sau khi thả công việc vào một ngày/giờ trên lịch: hỏi người dùng muốn
  /// dời chính công việc đó hay sao chép sang vị trí này. Hộp thoại làm mờ nền app.
  Future<void> _chooseMoveOrCopy(TaskModel task, DateTime day, int hour) async {
    final minute = task.dueDate?.minute ?? 0;
    final when = DateTime(day.year, day.month, day.day, hour, minute);
    final whenLabel =
        '${when.day.toString().padLeft(2, '0')}/'
        '${when.month.toString().padLeft(2, '0')} '
        '${when.hour.toString().padLeft(2, '0')}:'
        '${when.minute.toString().padLeft(2, '0')}';

    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text('“${task.title}”'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'move'),
            child: Text('Dời sang $whenLabel'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'copy'),
            child: Text('Sao chép sang $whenLabel'),
          ),
        ],
      ),
    );

    if (!mounted || choice == null) {
      return;
    }
    if (choice == 'move') {
      await _changeTaskTime(task, when);
    } else {
      await _copyTaskToDay(task, day, hour: hour);
    }
  }

  Future<void> _deleteTask(TaskModel task) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa công việc?'),
        content: Text('Bạn có chắc muốn xóa “${task.title}” không?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (shouldDelete != true || !mounted) {
      return;
    }

    final deletedTask = task.copy();
    await LocalDb.deleteTask(task.id);
    await _reloadTasks();
    if (!mounted) {
      return;
    }
    final controller = showUndo(
      ScaffoldMessenger.of(context),
      'Đã xóa công việc',
      Undo.deletedTask(deletedTask),
    );
    // Chỉ xóa tệp đính kèm khi người dùng không hoàn tác.
    final reason = await controller.closed;
    if (reason != SnackBarClosedReason.action) {
      await AttachmentService.deleteFiles(deletedTask.attachments);
    }
  }

  static const _statusLabels = ['Tất cả', 'Đang làm', 'Hoàn thành'];

  bool get _hasExtraFilter =>
      _deadlineFilter != _DeadlineFilter.all ||
      _taskSort != _TaskSort.deadline ||
      _freeMinutes != null;

  /// Một hàng duy nhất: lọc theo trạng thái, và nút mở bộ lọc chi tiết.
  Widget _buildTaskToolbar() {
    return Row(
      children: [
        Expanded(
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              for (var i = 0; i < _statusLabels.length; i++)
                ButtonSegment<int>(value: i, label: Text(_statusLabels[i])),
            ],
            selected: {_selectedFilter},
            onSelectionChanged: (selection) =>
                setState(() => _selectedFilter = selection.first),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'Lọc và sắp xếp',
          onPressed: _showFilterSheet,
          icon: Badge(
            isLabelVisible: _hasExtraFilter,
            child: const Icon(Icons.tune_rounded),
          ),
        ),
      ],
    );
  }

  /// Bộ lọc hạn chót và thứ tự sắp xếp, đặt trong bottom sheet cho gọn màn hình.
  Future<void> _showFilterSheet() {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          void update(VoidCallback change) {
            setState(change);
            setSheetState(() {});
          }

          Widget chip<T>(
            String label,
            T value,
            T current,
            ValueChanged<T> set,
          ) {
            return ChoiceChip(
              label: Text(label),
              selected: value == current,
              onSelected: (_) => update(() => set(value)),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Lọc và sắp xếp',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _hasExtraFilter
                            ? () => update(() {
                                _deadlineFilter = _DeadlineFilter.all;
                                _taskSort = _TaskSort.deadline;
                                _freeMinutes = null;
                              })
                            : null,
                        child: const Text('Đặt lại'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Hạn chót',
                    style: TextStyle(
                      color: AppTheme.mutedText(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      chip(
                        'Tất cả',
                        _DeadlineFilter.all,
                        _deadlineFilter,
                        (v) => _deadlineFilter = v,
                      ),
                      chip(
                        'Quá hạn',
                        _DeadlineFilter.overdue,
                        _deadlineFilter,
                        (v) => _deadlineFilter = v,
                      ),
                      chip(
                        'Hôm nay',
                        _DeadlineFilter.today,
                        _deadlineFilter,
                        (v) => _deadlineFilter = v,
                      ),
                      chip(
                        'Sắp tới',
                        _DeadlineFilter.upcoming,
                        _deadlineFilter,
                        (v) => _deadlineFilter = v,
                      ),
                      chip(
                        'Không hạn chót',
                        _DeadlineFilter.noDeadline,
                        _deadlineFilter,
                        (v) => _deadlineFilter = v,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Sắp xếp',
                    style: TextStyle(
                      color: AppTheme.mutedText(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      chip(
                        'Hạn chót gần nhất',
                        _TaskSort.deadline,
                        _taskSort,
                        (v) => _taskSort = v,
                      ),
                      chip(
                        'Ưu tiên',
                        _TaskSort.priority,
                        _taskSort,
                        (v) => _taskSort = v,
                      ),
                      chip(
                        'Mới tạo trước',
                        _TaskSort.newest,
                        _taskSort,
                        (v) => _taskSort = v,
                      ),
                      chip(
                        'Cũ tạo trước',
                        _TaskSort.oldest,
                        _taskSort,
                        (v) => _taskSort = v,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Tôi đang có bao nhiêu phút rảnh?',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      chip<int?>(
                        'Không lọc',
                        null,
                        _freeMinutes,
                        (v) => _freeMinutes = v,
                      ),
                      chip<int?>(
                        '10 phút',
                        10,
                        _freeMinutes,
                        (v) => _freeMinutes = v,
                      ),
                      chip<int?>(
                        '15 phút',
                        15,
                        _freeMinutes,
                        (v) => _freeMinutes = v,
                      ),
                      chip<int?>(
                        '30 phút',
                        30,
                        _freeMinutes,
                        (v) => _freeMinutes = v,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Thanh bên trái chứa danh sách công việc. Kéo một thẻ sẽ đóng thanh này để
  /// lộ lịch, nên có thể thả thẻ vào ô ngày.
  List<Widget> _buildTaskPanel(
    BuildContext context,
    List<TaskModel> visibleTasks,
  ) {
    final width = MediaQuery.sizeOf(context).width * 0.9;
    return [
      if (_taskPanelOpen)
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => _taskPanelOpen = false),
            child: const ColoredBox(color: Color(0x80000000)),
          ),
        ),
      AnimatedPositioned(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        top: 0,
        bottom: 0,
        left: _taskPanelOpen ? 0 : -width,
        width: width,
        child: Material(
          color: AppTheme.pageBackground(context),
          elevation: 8,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Công việc của bạn',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '${visibleTasks.length} mục',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                      IconButton(
                        tooltip: 'Nhập từ văn bản',
                        onPressed: () => showDeadlineImportSheet(
                          context,
                          onChanged: _reloadTasks,
                        ),
                        icon: const Icon(Icons.content_paste_go_rounded),
                      ),
                    ],
                  ),
                  Text(
                    'Giữ một thẻ rồi kéo vào ô ngày trong lịch để tạo bản sao.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.mutedText(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildTaskToolbar(),
                  const SizedBox(height: 12),
                  Expanded(
                    child: visibleTasks.isEmpty
                        ? ListView(
                            children: [
                              HomeEmptyState(hasTasks: _tasks.isNotEmpty),
                            ],
                          )
                        : ListView.builder(
                            itemCount: visibleTasks.length,
                            itemBuilder: (context, index) {
                              final task = visibleTasks[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: LongPressDraggable<TaskModel>(
                                  data: task,
                                  // Đóng thanh bên để thả thẻ lên lịch phía sau.
                                  onDragStarted: _onTaskDragStarted,
                                  onDragEnd: (_) => _dragHoverDay.value = null,
                                  dragAnchorStrategy:
                                      (draggable, context, position) =>
                                          _TaskDragFeedback.anchor,
                                  feedback: _TaskDragFeedback(
                                    task: task,
                                    hoverDay: _dragHoverDay,
                                  ),
                                  childWhenDragging: Opacity(
                                    opacity: 0.4,
                                    child: TaskCard(
                                      task: task,
                                      onToggleCompleted: () =>
                                          _toggleCompleted(task),
                                      onEdit: () => _goToEditTask(task),
                                      onDelete: () => _deleteTask(task),
                                      onSpeak: () => _speakTask(task),
                                    ),
                                  ),
                                  child: TaskCard(
                                    task: task,
                                    onToggleCompleted: () =>
                                        _toggleCompleted(task),
                                    onEdit: () => _goToEditTask(task),
                                    onDelete: () => _deleteTask(task),
                                    onSpeak: () => _speakTask(task),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  bool _taskPanelOpen = false;
  bool _assistantOpen = false;

  /// Gắn vào mục "Lịch tháng" để cuộn tới khi bắt đầu kéo công việc.
  final GlobalKey _calendarSectionKey = GlobalKey();

  void _onTaskDragStarted() {
    setState(() => _taskPanelOpen = false);
    // Chờ khung hình hiện tại dựng xong rồi mới cuộn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _calendarSectionKey.currentContext;
      if (context == null || !context.mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    });
  }

  /// Ngày đang được rê tới khi kéo công việc, dùng để hiện gợi ý trên bản xem trước.
  final ValueNotifier<DateTime?> _dragHoverDay = ValueNotifier<DateTime?>(null);

  @override
  Widget build(BuildContext context) {
    final completedCount = _tasks.where((task) => task.isCompleted).length;
    final pendingCount = _tasks.length - completedCount;
    final visibleTasks = _visibleTasks;

    return PopScope(
      canPop: !widget.isActive || (!_taskPanelOpen && !_assistantOpen),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (_assistantOpen) {
            _assistantOpen = false;
          } else {
            _taskPanelOpen = false;
          }
        });
      },
      child: AssistantBubble(
        open: _assistantOpen,
        onOpenChanged: _setAssistantOpen,
        // Danh sách công việc có nút ở mép phải, không để nút tròn che mất.
        showButton: !_taskPanelOpen,
        chat: HomeAssistantChat(
          tasks: _tasks,
          onChanged: _reloadTasks,
          onClose: () => _setAssistantOpen(false),
        ),
        child: Scaffold(
          backgroundColor: AppTheme.pageBackground(context),
          appBar: AppBar(
            backgroundColor: AppTheme.pageBackground(context),
            leading: IconButton(
              tooltip: 'Công việc của bạn',
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => setState(() => _taskPanelOpen = true),
            ),
            titleSpacing: 4,
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    'Pic/Icon.png',
                    width: 38,
                    height: 38,
                    fit: BoxFit.cover,
                    cacheWidth: 152,
                    semanticLabel: 'Quản lý cá nhân',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 360,
                      height: 38,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Tìm việc',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 0,
                          ),
                          filled: true,
                          fillColor: AppTheme.inputFill(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              ValueListenableBuilder<SyncStatus>(
                valueListenable: SyncService.status,
                builder: (context, status, _) {
                  final (icon, color, tooltip) = switch (status) {
                    SyncStatus.localOnly => (
                      Icons.cloud_off_rounded,
                      Colors.grey,
                      'Chỉ lưu trên máy',
                    ),
                    SyncStatus.pending => (
                      Icons.cloud_sync_rounded,
                      const Color(0xFFE08E0B),
                      'Đang chờ đồng bộ',
                    ),
                    SyncStatus.synced => (
                      Icons.cloud_done_rounded,
                      const Color(0xFF25855A),
                      'Đã đồng bộ',
                    ),
                    SyncStatus.error => (
                      Icons.cloud_off_rounded,
                      const Color(0xFFC64B3C),
                      'Lỗi đồng bộ',
                    ),
                  };
                  return IconButton(
                    tooltip: tooltip,
                    onPressed: _showSyncInfo,
                    icon: Icon(icon, color: color),
                  );
                },
              ),
              PopupMenuButton<String>(
                tooltip: 'Tài khoản',
                onSelected: (value) async {
                  if (value == 'sign_out') {
                    await _confirmSignOut();
                  }
                  if (value == 'sign_in') {
                    await SettingsService.setGuestMode(false);
                  }
                  if (value == 'settings' && context.mounted) {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                    await _reloadTasks();
                  }
                  if (value == 'advisor' && context.mounted) {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TaskAdvisorScreen(tasks: _tasks),
                      ),
                    );
                  }
                  if (value == 'statistics' && context.mounted) {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StatisticsScreen(),
                      ),
                    );
                  }
                  if (value == 'health' && context.mounted) {
                    await _openHealth();
                  }
                },
                itemBuilder: (context) {
                  final user = AuthService.currentUser;
                  return [
                    PopupMenuItem(
                      enabled: false,
                      child: Text(
                        user?.email ?? 'Chưa đăng nhập',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'advisor',
                      child: Text('Trợ lý công việc'),
                    ),
                    const PopupMenuItem(
                      value: 'statistics',
                      child: Text('Thống kê'),
                    ),
                    const PopupMenuItem(
                      value: 'health',
                      child: Text('Lộ trình sức khỏe'),
                    ),
                    const PopupMenuItem(
                      value: 'settings',
                      child: Text('Cài đặt'),
                    ),
                    const PopupMenuDivider(),
                    if (user == null)
                      const PopupMenuItem(
                        value: 'sign_in',
                        child: Text('Đăng nhập để đồng bộ'),
                      )
                    else
                      const PopupMenuItem(
                        value: 'sign_out',
                        child: Text('Đăng xuất'),
                      ),
                  ];
                },
                icon: const Icon(Icons.account_circle_outlined),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async => _reloadTasks(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  children: [
                    ValueListenableBuilder<List<Habit>>(
                      valueListenable: HabitRepository.habits,
                      builder: (context, _, _) => _SummaryLine(
                        pending: pendingCount,
                        completed: completedCount,
                        overdue: _tasks
                            .where(
                              (task) =>
                                  !task.isCompleted &&
                                  task.dueDate != null &&
                                  task.dueDate!.isBefore(DateTime.now()),
                            )
                            .length,
                        streak: _bestHabitStreak(),
                        onStreakTap: _showHabitDetails,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TodayCard(
                      overview: _today,
                      onOpenTasks: () => setState(() => _taskPanelOpen = true),
                      onOpenFinance: () => widget.onOpenFinance?.call(),
                      onOpenHealth: _openHealth,
                      onOpenTask: _goToEditTask,
                      onOpenFixedCosts: _openFixedCosts,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _goToAddTask,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accent(context),
                        foregroundColor: AppTheme.onAccent(context),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Thêm công việc'),
                    ),
                    const SizedBox(height: 20),
                    KeyedSubtree(
                      key: _calendarSectionKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Lịch tháng',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          CalendarViewToggle(
                            weekMode: _calendarWeekMode,
                            onChanged: _setCalendarWeekMode,
                          ),
                          const SizedBox(height: 10),
                          if (_calendarWeekMode)
                            WeekCalendar(
                              weekStart: WeekCalendar.mondayOf(
                                _selectedCalendarDate,
                              ),
                              selectedDate: _selectedCalendarDate,
                              tasks: _tasks,
                              onPreviousWeek: () => _changeWeek(-1),
                              onNextWeek: () => _changeWeek(1),
                              onDateSelected: _selectCalendarDate,
                              onTaskDropped: _chooseMoveOrCopy,
                              onTaskHover: (slot) => _dragHoverDay.value = slot,
                              onTaskTimeChanged: _changeTaskTime,
                              onTaskMoved: _chooseMoveOrCopy,
                              onTaskCopied: (task, day, hour) =>
                                  _copyTaskToDay(task, day, hour: hour),
                              onTaskDeleteRequested: _deleteTask,
                              dropAnchor: _TaskDragFeedback.anchor,
                            )
                          else
                            ReminderCalendar(
                              focusedMonth: _focusedMonth,
                              selectedDate: _selectedCalendarDate,
                              tasks: _tasks,
                              onPreviousMonth: () => _changeMonth(-1),
                              onNextMonth: () => _changeMonth(1),
                              onDateSelected: _selectCalendarDate,
                              onTaskDropped: (task, day) => _chooseMoveOrCopy(
                                task,
                                day,
                                task.dueDate?.hour ?? 9,
                              ),
                              onTaskHover: (day) => _dragHoverDay.value = day,
                            ),
                          const SizedBox(height: 14),
                          SelectedDaySummary(
                            date: _selectedCalendarDate,
                            tasks: _selectedDayTasks,
                            onEdit: _goToEditTask,
                            onMove: _pickNewTime,
                            onDelete: _deleteTask,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Mở danh sách công việc ở thanh bên trái (chạm biểu tượng ☰).',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.mutedText(context),
                      ),
                    ),
                  ],
                ),
              ),
              ..._buildTaskPanel(context, visibleTasks),
            ],
          ),
        ),
      ),
    );
  }
}

/// Một dòng tóm tắt thay cho ba ô thống kê: đang làm, hoàn thành, quá hạn.
class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.pending,
    required this.completed,
    required this.overdue,
    required this.streak,
    required this.onStreakTap,
  });

  final int pending;
  final int completed;
  final int overdue;

  /// Chuỗi ngày thói quen dài nhất hiện tại; chạm chip lửa để xem chi tiết.
  final int streak;
  final VoidCallback onStreakTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _stat(
              Icons.timelapse_rounded,
              '$pending',
              'đang làm',
              const Color(0xFFE08E0B),
            ),
            _stat(
              Icons.task_alt_rounded,
              '$completed',
              'hoàn thành',
              const Color(0xFF25855A),
            ),
            _stat(
              Icons.warning_amber_rounded,
              '$overdue',
              'quá hạn',
              const Color(0xFFC64B3C),
            ),
            Tooltip(
              message: 'Thói quen hằng ngày',
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onStreakTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        color: Color(0xFFE8711A),
                        size: 20,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '$streak',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(IconData icon, String value, String label, Color color) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '$value $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bản xem trước khi kéo một công việc, hiện tên và hạn chót.
class _TaskDragFeedback extends StatelessWidget {
  const _TaskDragFeedback({required this.task, required this.hoverDay});

  static const double width = 190;
  static const double height = 56;

  /// Điểm neo: giữa cạnh dưới của bản xem trước, lệch lên trên ngón tay 24px,
  /// để bản xem trước nằm phía trên ngón và không che thông tin.
  static const Offset anchor = Offset(width / 2, height + 24);

  final TaskModel task;
  final ValueNotifier<DateTime?> hoverDay;

  static String _formatDay(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    // Bản xem trước thu nhỏ để không che lịch phía dưới ngón tay.
    return Material(
      color: Colors.transparent,
      child: Container(
        width: _TaskDragFeedback.width,
        height: _TaskDragFeedback.height,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.accent(context), width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: ValueListenableBuilder<DateTime?>(
          valueListenable: hoverDay,
          builder: (context, day, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                day == null
                    ? 'Kéo tới một ngày trên lịch'
                    : day.hour == 0 && day.minute == 0
                    ? 'Thả vào ${_formatDay(day)}'
                    : 'Thả vào ${_formatDay(day)} · '
                          '${day.hour.toString().padLeft(2, '0')}:00',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: day == null
                      ? AppTheme.mutedText(context)
                      : AppTheme.accent(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
