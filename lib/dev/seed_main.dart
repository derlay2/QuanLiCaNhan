// Entry point chỉ dùng để test AI trên máy ảo:
//   flutter run -t lib/dev/seed_main.dart -d emulator-5554
// Thêm dữ liệu mẫu (công việc + chi tiêu) một lần duy nhất, rồi mở app như bình thường.
// Không được import file này từ code sản phẩm.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import '../database/expense_db.dart';
import '../database/local_db.dart';
import '../firebase_options.dart';
import '../main.dart' as app;
import '../services/alarm_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  await ExpenseDb.switchUser(AuthService.currentUser?.uid);
  await SettingsService.init();
  await _seedIfEmpty();
  runApp(const app.MyApp());
}

Future<void> _seedIfEmpty() async {
  if (LocalDb.getAllTasks().isNotEmpty || ExpenseDb.getAll().isNotEmpty) {
    return;
  }
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  DateTime at(DateTime day, int hour, [int minute = 0]) =>
      DateTime(day.year, day.month, day.day, hour, minute);

  final tasks = <_Seed>[
    _Seed(
      'Nộp báo cáo tuần cho sếp',
      at(today.subtract(const Duration(days: 2)), 17),
      'work',
      2,
    ),
    _Seed(
      'Gửi hóa đơn cho khách hàng',
      at(today.subtract(const Duration(days: 1)), 10),
      'work',
      2,
    ),
    _Seed('Họp nhóm dự án lúc 9h', at(today, 9), 'work', 2),
    _Seed('Mua quà sinh nhật mẹ', at(today, 18), 'personal', 1),
    _Seed('Đóng tiền điện', at(today, 21), 'personal', 2),
    _Seed(
      'Ôn tập chương 3 môn Toán',
      at(today.add(const Duration(days: 1)), 20),
      'study',
      1,
    ),
    _Seed(
      'Đặt lịch khám răng',
      at(today.add(const Duration(days: 1)), 8),
      'health',
      1,
    ),
    _Seed(
      'Hoàn thành bài tập Flutter',
      at(today.add(const Duration(days: 3)), 23, 59),
      'study',
      2,
    ),
    _Seed('Chạy bộ 5km', null, 'health', 0),
    _Seed('Đọc sách Atomic Habits', null, 'personal', 0),
  ];

  for (final seed in tasks) {
    await LocalDb.createTask(
      title: seed.title,
      dueDate: seed.dueDate,
      categoryId: seed.categoryId,
      priorityLevel: seed.priority,
      historyDescription: 'Dữ liệu mẫu để test AI',
    );
  }

  final expenses = <_ExpenseSeed>[
    _ExpenseSeed(45000, false, 'food', today, 'Cơm trưa văn phòng'),
    _ExpenseSeed(30000, false, 'transport', today, 'Đổ xăng'),
    _ExpenseSeed(
      120000,
      false,
      'food',
      today.subtract(const Duration(days: 1)),
      'Đi ăn với bạn',
    ),
    _ExpenseSeed(
      350000,
      false,
      'shopping',
      today.subtract(const Duration(days: 2)),
      'Mua áo khoác',
    ),
    _ExpenseSeed(
      1200000,
      false,
      'bills',
      today.subtract(const Duration(days: 3)),
      'Tiền điện nước',
    ),
    _ExpenseSeed(
      200000,
      false,
      'entertainment',
      today.subtract(const Duration(days: 4)),
      'Xem phim cuối tuần',
    ),
    _ExpenseSeed(
      60000,
      false,
      'health',
      today.subtract(const Duration(days: 5)),
      'Mua thuốc',
    ),
    _ExpenseSeed(
      15000000,
      true,
      'salary',
      today.subtract(const Duration(days: 7)),
      'Lương tháng',
    ),
    _ExpenseSeed(
      2000000,
      true,
      'business',
      today.subtract(const Duration(days: 4)),
      'Freelance thiết kế',
    ),
  ];

  for (final e in expenses) {
    await ExpenseDb.add(
      amount: e.amount,
      isIncome: e.isIncome,
      categoryId: e.categoryId,
      date: e.date,
      note: e.note,
    );
  }
}

class _Seed {
  const _Seed(this.title, this.dueDate, this.categoryId, this.priority);

  final String title;
  final DateTime? dueDate;
  final String categoryId;
  final int priority;
}

class _ExpenseSeed {
  const _ExpenseSeed(
    this.amount,
    this.isIncome,
    this.categoryId,
    this.date,
    this.note,
  );

  final int amount;
  final bool isIncome;
  final String categoryId;
  final DateTime date;
  final String note;
}
