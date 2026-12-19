import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';

import 'ai/suggestion_feedback.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'database/expense_db.dart';
import 'database/local_db.dart';
import 'firebase_options.dart';
import 'screens/alarm_screen.dart';
import 'screens/login_screen.dart';
import 'services/alarm_service.dart';
import 'ai/life_data.dart';
import 'services/home_widget_service.dart';
import 'utils/home_widget_snapshot.dart';
import 'services/notification_service.dart';
import 'services/settings_service.dart';
import 'services/sync_service.dart';
import 'screens/root_screen.dart';
import 'theme/app_theme.dart';
import 'services/auth_service.dart';
import 'widgets/app_lock_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android có thể đã tự khởi tạo Firebase từ google-services.json.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') {
      rethrow;
    }
  }
  await AuthService.initialize();
  await NotificationService.init();
  await AlarmService.init();
  await LocalDb.init(userId: AuthService.currentUser?.uid);
  unawaited(NotificationService.applyPendingCompletions());
  HomeWidgetService.init();
  // Widget đọc công việc, chi tiêu, ngân sách và hồ sơ sức khỏe. Khi bất kỳ
  // dữ liệu nào đổi, bản chụp được dựng lại từ cùng một nguồn.
  HomeWidgetService.snapshotBuilder = () =>
      HomeWidgetSnapshot.fromData(LifeData.load(LocalDb.getAllTasks()));
  ExpenseDb.changes.addListener(
    () => unawaited(HomeWidgetService.requestRefresh()),
  );
  unawaited(HomeWidgetService.requestRefresh());
  await SuggestionFeedback.init();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final StreamSubscription<Set<AlarmSettings>> _alarmSubscription;
  int? _shownAlarmId;

  @override
  void initState() {
    super.initState();
    // Mở màn hình báo thức khi có báo thức đổ chuông, kể cả khi ứng dụng được
    // khởi động từ thông báo toàn màn hình.
    _alarmSubscription = AlarmService.ringing.listen(_showRingingAlarm);
  }

  Future<void> _showRingingAlarm(Set<AlarmSettings> alarms) async {
    final navigator = _navigatorKey.currentState;
    if (alarms.isEmpty || _shownAlarmId != null) {
      return;
    }
    if (navigator == null) {
      // Navigator chưa sẵn sàng ở khung hình đầu tiên.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showRingingAlarm(alarms),
      );
      return;
    }

    final alarm = alarms.first;
    _shownAlarmId = alarm.id;
    await navigator.push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => AlarmScreen(alarm: alarm),
      ),
    );
    _shownAlarmId = null;
  }

  @override
  void dispose() {
    _alarmSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Quản lý cá nhân',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      // Tạm khóa ở chế độ sáng: nhiều màn hình còn đặt màu cứng (259 chỗ),
      // bật theme tối lúc này làm chữ và thẻ bị mất tương phản.
      themeMode: ThemeMode.light,
      home: const _AuthGate(),
      // Khóa ứng dụng (nếu người dùng bật) phủ lên toàn bộ màn hình.
      builder: (context, child) => AppLockGate(child: child),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  User? _user;
  bool _isLoading = true;
  late final StreamSubscription<User?> _authSubscription;
  Future<void> _userPreparation = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _user = AuthService.currentUser;
    _authSubscription = AuthService.authStateChanges.listen(_handleUserChanged);
    SettingsService.guestMode.addListener(_onGuestModeChanged);
    _userPreparation = _prepareUser(_user, initial: true);
  }

  void _onGuestModeChanged() => setState(() {});

  void _handleUserChanged(User? user) {
    if (user?.uid == _user?.uid) {
      return;
    }
    if (user != null) {
      // Đã có tài khoản: lần sau đăng xuất sẽ quay về màn hình đăng nhập.
      SettingsService.setGuestMode(false);
    }
    _user = user;
    _userPreparation = _userPreparation.then((_) => _prepareUser(user));
  }

  Future<void> _prepareUser(User? user, {bool initial = false}) async {
    if (!initial && mounted) {
      setState(() => _isLoading = true);
    }

    await NotificationService.cancelAll();
    await LocalDb.switchUser(user?.uid);
    await ExpenseDb.switchUser(user?.uid);
    NotificationService.setUser(user?.uid);
    final tasks = await LocalDb.refreshPriorities();
    await NotificationService.syncTasks(tasks);
    // Không chờ mạng: đồng bộ chạy nền, ứng dụng dùng dữ liệu trên máy ngay.
    await SyncService.start(user?.uid);

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    SettingsService.guestMode.removeListener(_onGuestModeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _user == null && !SettingsService.guestMode.value
        ? const LoginScreen()
        : const RootScreen();
  }
}
