import 'package:flutter/material.dart';

import '../database/local_db.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../services/sync_service.dart';
import '../services/vietnamese_tts.dart';
import '../widgets/quick_schedule_panel.dart';
import '../widgets/task_card.dart';
import 'add_task_screen.dart';
import 'health_plan_screen.dart';
import 'settings_screen.dart';
import 'statistics_screen.dart';
import 'task_advisor_screen.dart';

enum _DeadlineFilter { all, today, upcoming, overdue, noDeadline }

enum _TaskSort { deadline, priority, newest, oldest }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<TaskModel> _tasks = <TaskModel>[];
  int _selectedFilter = 0;
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedCalendarDate = DateUtils.dateOnly(DateTime.now());
  final _searchController = TextEditingController();
  final _tts = VietnameseTts();
  _DeadlineFilter _deadlineFilter = _DeadlineFilter.all;
  _TaskSort _taskSort = _TaskSort.deadline;

  List<TaskModel> get _visibleTasks {
    final searchText = _searchController.text.trim().toLowerCase();
    final visibleTasks = _tasks.where((task) {
      final matchesSearch =
          searchText.isEmpty || task.title.toLowerCase().contains(searchText);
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
      return matchesSearch && matchesStatus && matchesDeadline;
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

  void _selectCalendarDate(DateTime date) {
    setState(() {
      _selectedCalendarDate = date;
      _focusedMonth = DateTime(date.year, date.month);
    });
  }

  @override
  void dispose() {
    LocalDb.externalChanges.removeListener(_reloadTasks);
    _searchController.dispose();
    _tts.dispose();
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
          const SnackBar(
            content: Text('Máy chưa có giọng tiếng Việt để đọc'),
          ),
        );
    }
  }

  @override
  void initState() {
    super.initState();
    // Tải lại khi có công việc được đồng bộ từ máy khác.
    LocalDb.externalChanges.addListener(_reloadTasks);
    _reloadTasks();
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
    });
  }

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
    await LocalDb.toggleCompleted(task.id);
    await _reloadTasks();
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
    ScaffoldMessenger.of(context).clearSnackBars();
    final controller = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Đã xóa công việc'),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            await LocalDb.restoreTask(deletedTask);
            await _reloadTasks();
          },
        ),
      ),
    );
    // Chỉ xóa tệp đính kèm khi người dùng không hoàn tác.
    final reason = await controller.closed;
    if (reason != SnackBarClosedReason.action) {
      await AttachmentService.deleteFiles(deletedTask.attachments);
    }
  }

  @override
  Widget build(BuildContext context) {
    final completedCount = _tasks.where((task) => task.isCompleted).length;
    final pendingCount = _tasks.length - completedCount;
    final visibleTasks = _visibleTasks;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F8),
        titleSpacing: 20,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quản lý cá nhân',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            Text(
              'Tập trung vào điều quan trọng nhất',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Trợ lý công việc',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TaskAdvisorScreen(tasks: _tasks),
              ),
            ),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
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
              if (value == 'statistics' && context.mounted) {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StatisticsScreen(),
                  ),
                );
              }
              if (value == 'health' && context.mounted) {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HealthPlanScreen(),
                  ),
                );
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
                  value: 'statistics',
                  child: Text('Thống kê'),
                ),
                const PopupMenuItem(
                  value: 'health',
                  child: Text('Lộ trình sức khỏe'),
                ),
                const PopupMenuItem(value: 'settings', child: Text('Cài đặt')),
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
      body: RefreshIndicator(
        onRefresh: () async => _reloadTasks(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            Row(
              children: [
                Expanded(
                  child: _SummaryTile(
                    label: 'Tổng công việc',
                    value: '${_tasks.length}',
                    icon: Icons.checklist_rounded,
                    color: const Color(0xFF176B87),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryTile(
                    label: 'Đang làm',
                    value: '$pendingCount',
                    icon: Icons.timelapse_rounded,
                    color: const Color(0xFFE08E0B),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryTile(
                    label: 'Hoàn thành',
                    value: '$completedCount',
                    icon: Icons.task_alt_rounded,
                    color: const Color(0xFF25855A),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            QuickSchedulePanel(tasks: _tasks, onChanged: _reloadTasks),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Tìm theo tên công việc',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: const Text(
                'Lịch tháng',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              children: [
                const SizedBox(height: 8),
                _ReminderCalendar(
                  focusedMonth: _focusedMonth,
                  selectedDate: _selectedCalendarDate,
                  tasks: _tasks,
                  onPreviousMonth: () => _changeMonth(-1),
                  onNextMonth: () => _changeMonth(1),
                  onDateSelected: _selectCalendarDate,
                ),
                const SizedBox(height: 14),
                _SelectedDaySummary(
                  date: _selectedCalendarDate,
                  tasks: _selectedDayTasks,
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  'Công việc của bạn',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text(
                  '${visibleTasks.length} mục',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'Tất cả',
                    selected: _selectedFilter == 0,
                    onSelected: () => setState(() => _selectedFilter = 0),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Đang làm',
                    selected: _selectedFilter == 1,
                    onSelected: () => setState(() => _selectedFilter = 1),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Hoàn thành',
                    selected: _selectedFilter == 2,
                    onSelected: () => setState(() => _selectedFilter = 2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'Hạn chót: Tất cả',
                    selected: _deadlineFilter == _DeadlineFilter.all,
                    onSelected: () =>
                        setState(() => _deadlineFilter = _DeadlineFilter.all),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Quá hạn',
                    selected: _deadlineFilter == _DeadlineFilter.overdue,
                    onSelected: () => setState(
                      () => _deadlineFilter = _DeadlineFilter.overdue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Hôm nay',
                    selected: _deadlineFilter == _DeadlineFilter.today,
                    onSelected: () =>
                        setState(() => _deadlineFilter = _DeadlineFilter.today),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Sắp tới',
                    selected: _deadlineFilter == _DeadlineFilter.upcoming,
                    onSelected: () => setState(
                      () => _deadlineFilter = _DeadlineFilter.upcoming,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Không có hạn chót',
                    selected: _deadlineFilter == _DeadlineFilter.noDeadline,
                    onSelected: () => setState(
                      () => _deadlineFilter = _DeadlineFilter.noDeadline,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: PopupMenuButton<_TaskSort>(
                initialValue: _taskSort,
                onSelected: (sort) => setState(() => _taskSort = sort),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _TaskSort.deadline,
                    child: Text('Hạn chót gần nhất'),
                  ),
                  PopupMenuItem(
                    value: _TaskSort.priority,
                    child: Text('Sắp xếp theo ưu tiên'),
                  ),
                  PopupMenuItem(
                    value: _TaskSort.newest,
                    child: Text('Mới tạo trước'),
                  ),
                  PopupMenuItem(
                    value: _TaskSort.oldest,
                    child: Text('Cũ tạo trước'),
                  ),
                ],
                child: TextButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.sort_rounded),
                  label: Text(_sortLabel),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (visibleTasks.isEmpty)
              _EmptyState(hasTasks: _tasks.isNotEmpty)
            else
              ...visibleTasks.map(
                (task) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
                    task: task,
                    onToggleCompleted: () => _toggleCompleted(task),
                    onEdit: () => _goToEditTask(task),
                    onDelete: () => _deleteTask(task),
                    onSpeak: () => _speakTask(task),
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        // Hai tab nằm chung một IndexedStack nên mỗi nút cần hero tag riêng.
        heroTag: 'task_fab',
        onPressed: _goToAddTask,
        backgroundColor: const Color(0xFF176B87),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm công việc'),
      ),
    );
  }

  String get _sortLabel => switch (_taskSort) {
    _TaskSort.deadline => 'Deadline',
    _TaskSort.priority => 'Ưu tiên',
    _TaskSort.newest => 'Mới tạo',
    _TaskSort.oldest => 'Cũ tạo',
  };
}

class _ReminderCalendar extends StatelessWidget {
  const _ReminderCalendar({
    required this.focusedMonth,
    required this.selectedDate,
    required this.tasks,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onDateSelected,
  });

  final DateTime focusedMonth;
  final DateTime selectedDate;
  final List<TaskModel> tasks;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DateTime> onDateSelected;

  static const _monthNames = [
    'Tháng 1',
    'Tháng 2',
    'Tháng 3',
    'Tháng 4',
    'Tháng 5',
    'Tháng 6',
    'Tháng 7',
    'Tháng 8',
    'Tháng 9',
    'Tháng 10',
    'Tháng 11',
    'Tháng 12',
  ];

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(focusedMonth.year, focusedMonth.month);
    final daysInMonth = DateTime(
      focusedMonth.year,
      focusedMonth.month + 1,
      0,
    ).day;
    final leadingDays = firstDay.weekday - 1;
    final cellCount = ((leadingDays + daysInMonth + 6) ~/ 7) * 7;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_outlined,
                color: Color(0xFF176B87),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _monthNames[focusedMonth.month - 1],
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextSpan(
                        text: ' ${focusedMonth.year}',
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'Tháng trước',
                visualDensity: VisualDensity.compact,
                onPressed: onPreviousMonth,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Tháng sau',
                visualDensity: VisualDensity.compact,
                onPressed: onNextMonth,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
                .map(
                  (day) => Expanded(
                    child: Center(
                      child: Text(
                        day,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
              childAspectRatio: 0.8,
            ),
            itemBuilder: (context, index) {
              final dayNumber = index - leadingDays + 1;
              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const SizedBox.shrink();
              }

              final date = DateTime(
                focusedMonth.year,
                focusedMonth.month,
                dayNumber,
              );
              final dayTasks = tasks
                  .where((task) => DateUtils.isSameDay(task.dueDate, date))
                  .toList();
              final isSelected = DateUtils.isSameDay(date, selectedDate);
              final isToday = DateUtils.isSameDay(date, DateTime.now());

              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onDateSelected(date),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF176B87)
                        : isToday
                        ? const Color(0xFFE5F2F5)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: isToday && !isSelected
                        ? Border.all(color: const Color(0xFF176B87))
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNumber',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF172B35),
                          fontWeight: isToday || isSelected
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 5,
                        child: dayTasks.isEmpty
                            ? null
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  ...dayTasks
                                      .take(3)
                                      .map(
                                        (task) => Container(
                                          width: 4,
                                          height: 4,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? Colors.white
                                                : task.isCompleted
                                                ? const Color(0xFF25855A)
                                                : const Color(0xFFE08E0B),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _CalendarLegend(color: const Color(0xFFE08E0B), label: 'Có nhắc'),
              const SizedBox(width: 16),
              _CalendarLegend(color: const Color(0xFF25855A), label: 'Đã xong'),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chạm để xem ngày',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
      ],
    );
  }
}

class _SelectedDaySummary extends StatelessWidget {
  const _SelectedDaySummary({required this.date, required this.tasks});

  final DateTime date;
  final List<TaskModel> tasks;

  String _formatDate(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day/$month/${value.year}';
  }

  String _formatTime(DateTime value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4F5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.event_note_rounded, color: Color(0xFF176B87)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nhắc ngày ${_formatDate(date)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                if (tasks.isEmpty)
                  Text(
                    'Không có công việc nào được nhắc',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  )
                else
                  ...tasks.map(
                    (task) => Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '${_formatTime(task.dueDate!)}  ${task.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: task.isCompleted
                              ? Colors.grey.shade600
                              : const Color(0xFF172B35),
                          decoration: task.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (tasks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '${tasks.length}',
                style: const TextStyle(
                  color: Color(0xFF176B87),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: const Color(0xFF176B87),
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.grey.shade700,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(
        color: selected
            ? Colors.transparent
            : Colors.black.withValues(alpha: 0.08),
      ),
      showCheckmark: false,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasTasks});

  final bool hasTasks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(Icons.inbox_rounded, size: 52, color: Colors.blueGrey.shade200),
          const SizedBox(height: 14),
          Text(
            hasTasks ? 'Không có việc phù hợp' : 'Chưa có công việc nào',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            hasTasks
                ? 'Thử chọn bộ lọc khác để xem thêm.'
                : 'Bắt đầu bằng một việc nhỏ hôm nay.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
