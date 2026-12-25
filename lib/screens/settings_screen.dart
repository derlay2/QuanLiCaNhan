import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../ai/suggestion_feedback.dart';
import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../services/app_lock_service.dart';
import '../services/backup_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../utils/backup_codec.dart';
import '../utils/ics_codec.dart';
import '../utils/task_options.dart';
import '../utils/app_log.dart';
import 'learned_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late int _reminderMinutes;
  late bool _notificationsEnabled;
  late bool _alarmForImportant;
  late int _alarmMinPriority;
  late bool _smartSuggestions;
  late bool _appLock;
  bool? _hasPermission;
  bool? _canScheduleExact;
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    _reminderMinutes = SettingsService.reminderMinutes;
    _notificationsEnabled = SettingsService.notificationsEnabled;
    _alarmForImportant = SettingsService.alarmForImportant;
    _alarmMinPriority = SettingsService.alarmMinPriority;
    _smartSuggestions = SettingsService.smartSuggestions;
    _appLock = SettingsService.appLockEnabled;
    _loadPermission();
  }

  Future<void> _loadPermission() async {
    final granted = await NotificationService.hasPermission();
    final canExact = await NotificationService.canScheduleExact();
    final pending = await NotificationService.pendingCount();
    if (mounted) {
      setState(() {
        _hasPermission = granted;
        _canScheduleExact = canExact;
        _pendingCount = pending;
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _testNow() async {
    await NotificationService.showTest();
    if (mounted && _hasPermission == false) {
      _showMessage('Chưa có quyền thông báo nên sẽ không hiển thị');
    }
  }

  Future<void> _testScheduled() async {
    await NotificationService.scheduleTest(const Duration(seconds: 10));
    if (!mounted) {
      return;
    }
    _showMessage(
      'Đã hẹn thông báo sau 10 giây. Hãy khóa màn hình hoặc thoát app để thử',
    );
    await _loadPermission();
  }

  Future<void> _changeAppLock(bool enabled) async {
    final available = await AppLockService.isAvailable();
    if (!mounted) {
      return;
    }
    if (!available) {
      _showMessage(
        'Máy chưa cài vân tay hoặc mã khóa màn hình nên không thể bật khóa.',
      );
      return;
    }
    // Phải xác thực trước khi bật hoặc tắt, để người khác không tắt được khóa.
    final ok = await AppLockService.authenticate(
      enabled ? 'Xác nhận bật khóa ứng dụng' : 'Xác nhận tắt khóa ứng dụng',
    );
    if (!ok || !mounted) {
      return;
    }
    await SettingsService.setAppLockEnabled(enabled);
    if (!mounted) {
      return;
    }
    setState(() => _appLock = enabled);
    // Thông báo đã hẹn trước đó phải đổi theo chế độ hiện trên màn hình khóa.
    await _saveAndReschedule();
  }

  Future<void> _changeAlarmForImportant(bool enabled) async {
    setState(() => _alarmForImportant = enabled);
    await SettingsService.setAlarmForImportant(enabled);
    if (enabled) {
      await NotificationService.requestFullScreenPermission();
    }
    await _saveAndReschedule();
  }

  Future<void> _changeAlarmMinPriority(int? level) async {
    if (level == null) {
      return;
    }
    setState(() => _alarmMinPriority = level);
    await SettingsService.setAlarmMinPriority(level);
    await _saveAndReschedule();
  }

  Future<void> _testAlarm(TaskPriority priority) async {
    await NotificationService.scheduleTestAlarm(
      const Duration(seconds: 10),
      priority,
    );
    if (!mounted) {
      return;
    }
    _showMessage('Báo thức thử sẽ đổ chuông sau 10 giây. Hãy khóa màn hình');
    await _loadPermission();
  }

  Future<void> _requestExactAlarm() async {
    await NotificationService.requestExactAlarmPermission();
    // Quyền được cấp trong màn hình cài đặt hệ thống; khi quay lại, lên lịch
    // lại toàn bộ để dùng báo thức chính xác.
    await _saveAndReschedule();
    await _loadPermission();
  }

  Future<void> _saveAndReschedule() async {
    await SettingsService.setReminderMinutes(_reminderMinutes);
    await SettingsService.setNotificationsEnabled(_notificationsEnabled);
    await NotificationService.cancelAll();
    await NotificationService.syncTasks(LocalDb.getTasksSnapshot());
  }

  Future<void> _changeNotifications(bool enabled) async {
    setState(() => _notificationsEnabled = enabled);
    await _saveAndReschedule();
  }

  Future<void> _requestPermission() async {
    final granted = await NotificationService.requestPermissions();
    if (!mounted) {
      return;
    }
    setState(() => _hasPermission = granted);
    final message = switch (granted) {
      true => 'Đã cấp quyền thông báo',
      false => 'Quyền bị từ chối. Hãy bật thông báo trong cài đặt hệ thống',
      null => 'Thiết bị này không hỗ trợ yêu cầu quyền thông báo',
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _reminderLabel(int minutes) {
    if (minutes == 0) {
      return 'Đúng thời điểm hạn chót';
    }
    if (minutes % 1440 == 0) {
      return 'Trước ${minutes ~/ 1440} ngày';
    }
    if (minutes % 60 == 0) {
      return 'Trước ${minutes ~/ 60} giờ';
    }
    return 'Trước $minutes phút';
  }

  Future<void> _exportBackup() async {
    try {
      final content = BackupService.exportContent();
      final saved = await FilePicker.saveFile(
        fileName: 'sao-luu-quan-ly-ca-nhan.json',
        bytes: Uint8List.fromList(utf8.encode(content)),
        mimeType: 'application/json',
      );
      if (saved != null) {
        _showMessage(
          'Đã sao lưu. Tệp không được mã hóa và có cả hồ sơ sức khỏe, hãy cất '
          'ở nơi riêng tư.',
        );
      }
    } catch (error, stackTrace) {
      AppLog.error('settings_screen', error, stackTrace);
      _showMessage('Không sao lưu được dữ liệu.');
    }
  }

  Future<void> _restoreBackup() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked.isEmpty || picked.first.path == null) {
      return;
    }
    if (!mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Khôi phục dữ liệu?'),
        content: const Text(
          'Các công việc và khoản chi chưa có trên máy sẽ được thêm vào. '
          'Mục đã có chỉ được thay bằng bản sao lưu nếu bản đó mới hơn. '
          'Ngân sách và hồ sơ sức khỏe chỉ được điền khi máy chưa có. '
          'Không mục nào bị xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Khôi phục'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    try {
      final content = await File(picked.first.path!).readAsString();
      final data = BackupCodec.decode(content);
      final result = await BackupService.restore(data);
      _showMessage(
        'Công việc: thêm ${result.tasksRestored}, giữ ${result.tasksKept}. '
        'Chi tiêu: thêm ${result.expensesRestored}, giữ ${result.expensesKept}.'
        '${result.restoredPersonal.isEmpty ? '' : ' Đã khôi phục ${result.restoredPersonal.join(', ')}.'}',
      );
    } on BackupFormatException catch (error) {
      _showMessage(error.message);
    } catch (error, stackTrace) {
      AppLog.error('settings_screen', error, stackTrace);
      _showMessage('Không khôi phục được dữ liệu.');
    }
  }

  Future<void> _exportIcs() async {
    final tasks = LocalDb.getAllTasks();
    final withDeadline = tasks.where((task) => task.dueDate != null).toList();
    if (withDeadline.isEmpty) {
      _showMessage('Chưa có công việc nào có hạn chót để xuất.');
      return;
    }
    final content = IcsCodec.encodeTasks(withDeadline);
    try {
      final saved = await FilePicker.saveFile(
        fileName: 'cong-viec.ics',
        bytes: Uint8List.fromList(utf8.encode(content)),
        mimeType: 'text/calendar',
      );
      if (saved != null) {
        _showMessage('Đã xuất ${withDeadline.length} công việc');
      }
    } catch (error, stackTrace) {
      AppLog.error('settings_screen', error, stackTrace);
      _showMessage('Không xuất được tệp lịch.');
    }
  }

  @override
  Widget build(BuildContext context) {
    const reminderOptions = [0, 15, 30, 60, 180, 1440, 2880];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F8),
        title: const Text('Cài đặt'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const Text(
            'Thông báo',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  value: _notificationsEnabled,
                  title: const Text('Cho phép thông báo'),
                  subtitle: const Text('Nhắc hạn chót và công việc quá hạn'),
                  secondary: const Icon(Icons.notifications_active_outlined),
                  onChanged: _changeNotifications,
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _alarmForImportant,
                  title: const Text('Báo thức khi đến hạn'),
                  subtitle: const Text(
                    'Đổ chuông và hiện màn hình báo thức thay vì thông báo thường',
                  ),
                  secondary: const Icon(Icons.alarm_rounded),
                  onChanged: _notificationsEnabled
                      ? _changeAlarmForImportant
                      : null,
                ),
                if (_alarmForImportant && _notificationsEnabled)
                  ListTile(
                    leading: const SizedBox(),
                    title: const Text('Áp dụng cho'),
                    trailing: DropdownButton<int>(
                      value: _alarmMinPriority,
                      items: const [
                        DropdownMenuItem(value: 2, child: Text('Chỉ việc Cao')),
                        DropdownMenuItem(
                          value: 1,
                          child: Text('Từ Vừa trở lên'),
                        ),
                        DropdownMenuItem(
                          value: 0,
                          child: Text('Mọi công việc'),
                        ),
                      ],
                      onChanged: _changeAlarmMinPriority,
                    ),
                  ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.alarm_outlined),
                  title: const Text('Thời gian nhắc mặc định'),
                  subtitle: Text(_reminderLabel(_reminderMinutes)),
                  trailing: DropdownButton<int>(
                    value: _reminderMinutes,
                    items: reminderOptions
                        .map(
                          (minutes) => DropdownMenuItem(
                            value: minutes,
                            child: Text(_reminderLabel(minutes)),
                          ),
                        )
                        .toList(),
                    onChanged: (minutes) async {
                      if (minutes == null) {
                        return;
                      }
                      setState(() => _reminderMinutes = minutes);
                      await _saveAndReschedule();
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.security_outlined),
                  title: const Text('Quyền thông báo'),
                  subtitle: Text(switch (_hasPermission) {
                    true => 'Đã được cấp',
                    false => 'Chưa được cấp - thông báo sẽ không hiển thị',
                    null => 'Không xác định được trạng thái',
                  }),
                  trailing: IconButton(
                    tooltip: 'Cấp quyền',
                    onPressed: _requestPermission,
                    icon: const Icon(Icons.open_in_new_rounded),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Bảo mật',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile.adaptive(
              value: _appLock,
              title: const Text('Khóa ứng dụng'),
              subtitle: const Text(
                'Yêu cầu vân tay hoặc mã khóa máy mỗi khi mở lại app. '
                'Widget chỉ hiện số việc, không hiện nội dung. '
                'Mặc định tắt.',
              ),
              secondary: const Icon(Icons.lock_outline_rounded),
              onChanged: _changeAppLock,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Gợi ý thông minh',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.event_available_outlined),
              title: const Text('Xuất công việc ra lịch (.ics)'),
              subtitle: const Text(
                'Lưu các công việc thành tệp lịch để mở bằng ứng dụng lịch khác',
              ),
              onTap: _exportIcs,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Sao lưu dữ liệu'),
                  subtitle: const Text(
                    'Lưu công việc và chi tiêu thành tệp .json (không gồm tệp đính kèm)',
                  ),
                  onTap: _exportBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_outlined),
                  title: const Text('Khôi phục từ tệp sao lưu'),
                  subtitle: const Text(
                    'Thêm mục còn thiếu, không xóa mục nào trên máy',
                  ),
                  onTap: _restoreBackup,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  value: _smartSuggestions,
                  title: const Text('Gợi ý dựa trên thói quen'),
                  subtitle: const Text(
                    'Phân tích công việc và chi tiêu ngay trên máy, không gửi '
                    'dữ liệu đi đâu',
                  ),
                  secondary: const Icon(Icons.auto_awesome_rounded),
                  onChanged: (value) async {
                    setState(() => _smartSuggestions = value);
                    await SettingsService.setSmartSuggestions(value);
                    LocalDb.notifyExternalChange();
                    ExpenseDb.notifyExternalChange();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.psychology_outlined),
                  title: const Text('App đã học gì về bạn'),
                  subtitle: const Text('Xem và xóa những điều app tự học'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LearnedScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restart_alt_rounded),
                  title: const Text('Đặt lại gợi ý'),
                  subtitle: const Text(
                    'Hiện lại các gợi ý đã bỏ qua hoặc đã bị tắt',
                  ),
                  onTap: () async {
                    await SuggestionFeedback.reset();
                    LocalDb.notifyExternalChange();
                    ExpenseDb.notifyExternalChange();
                    if (context.mounted) {
                      _showMessage('Đã đặt lại gợi ý');
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Kiểm tra thông báo',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.alarm_on_rounded),
                  title: const Text('Báo thức chính xác'),
                  subtitle: Text(switch (_canScheduleExact) {
                    true => 'Đã bật - nhắc hạn đúng giờ',
                    false =>
                      'Chưa bật - Android có thể hoãn hoặc bỏ qua nhắc hạn',
                    null => 'Không áp dụng trên thiết bị này',
                  }),
                  trailing: _canScheduleExact == false
                      ? TextButton(
                          onPressed: _requestExactAlarm,
                          child: const Text('Bật'),
                        )
                      : null,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.schedule_rounded),
                  title: const Text('Thông báo đang chờ'),
                  subtitle: const Text('Số thông báo đã được lên lịch'),
                  trailing: Text('$_pendingCount'),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _testNow,
                          icon: const Icon(Icons.notifications_rounded),
                          label: const Text('Thử ngay'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _testScheduled,
                          icon: const Icon(Icons.timer_outlined),
                          label: const Text('Sau 10 giây'),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Thử báo thức sau 10 giây theo mức ưu tiên'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final priority in TaskPriority.values.reversed)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: FilledButton.icon(
                                  onPressed: () => _testAlarm(priority),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: priority.color,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.alarm_rounded,
                                    size: 18,
                                  ),
                                  label: Text(priority.label),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
