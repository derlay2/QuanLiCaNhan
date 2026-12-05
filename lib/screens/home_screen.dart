import 'package:flutter/material.dart';

import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../models/task_model.dart';
import '../services/attachment_service.dart';
import '../services/home_widget_service.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../services/sync_service.dart';
import '../services/vietnamese_tts.dart';
import '../widgets/deadline_import_sheet.dart';
import '../widgets/home/home_widgets.dart';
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
    HomeWidgetService.pendingRoute.removeListener(_handleWidgetRoute);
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
          const SnackBar(content: Text('Máy chưa có giọng tiếng Việt để đọc')),
        );
    }
  }

  @override
  void initState() {
    super.initState();
    // Tải lại khi có công việc được đồng bộ từ máy khác.
    LocalDb.externalChanges.addListener(_reloadTasks);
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
                  child: HomeSummaryTile(
                    label: 'Tổng công việc',
                    value: '${_tasks.length}',
                    icon: Icons.checklist_rounded,
                    color: const Color(0xFF176B87),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HomeSummaryTile(
                    label: 'Đang làm',
                    value: '$pendingCount',
                    icon: Icons.timelapse_rounded,
                    color: const Color(0xFFE08E0B),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HomeSummaryTile(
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
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () =>
                    showDeadlineImportSheet(context, onChanged: _reloadTasks),
                icon: const Icon(Icons.content_paste_go_rounded),
                label: const Text('Nhập từ văn bản'),
              ),
            ),
            const SizedBox(height: 8),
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
                ReminderCalendar(
                  focusedMonth: _focusedMonth,
                  selectedDate: _selectedCalendarDate,
                  tasks: _tasks,
                  onPreviousMonth: () => _changeMonth(-1),
                  onNextMonth: () => _changeMonth(1),
                  onDateSelected: _selectCalendarDate,
                ),
                const SizedBox(height: 14),
                SelectedDaySummary(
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
                  HomeFilterChip(
                    label: 'Tất cả',
                    selected: _selectedFilter == 0,
                    onSelected: () => setState(() => _selectedFilter = 0),
                  ),
                  const SizedBox(width: 8),
                  HomeFilterChip(
                    label: 'Đang làm',
                    selected: _selectedFilter == 1,
                    onSelected: () => setState(() => _selectedFilter = 1),
                  ),
                  const SizedBox(width: 8),
                  HomeFilterChip(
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
                  HomeFilterChip(
                    label: 'Hạn chót: Tất cả',
                    selected: _deadlineFilter == _DeadlineFilter.all,
                    onSelected: () =>
                        setState(() => _deadlineFilter = _DeadlineFilter.all),
                  ),
                  const SizedBox(width: 8),
                  HomeFilterChip(
                    label: 'Quá hạn',
                    selected: _deadlineFilter == _DeadlineFilter.overdue,
                    onSelected: () => setState(
                      () => _deadlineFilter = _DeadlineFilter.overdue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  HomeFilterChip(
                    label: 'Hôm nay',
                    selected: _deadlineFilter == _DeadlineFilter.today,
                    onSelected: () =>
                        setState(() => _deadlineFilter = _DeadlineFilter.today),
                  ),
                  const SizedBox(width: 8),
                  HomeFilterChip(
                    label: 'Sắp tới',
                    selected: _deadlineFilter == _DeadlineFilter.upcoming,
                    onSelected: () => setState(
                      () => _deadlineFilter = _DeadlineFilter.upcoming,
                    ),
                  ),
                  const SizedBox(width: 8),
                  HomeFilterChip(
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
              HomeEmptyState(hasTasks: _tasks.isNotEmpty)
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
