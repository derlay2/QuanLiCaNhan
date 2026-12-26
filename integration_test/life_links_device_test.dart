// 222 ca thử trên máy Android cho liên kết việc - tiền - sức khỏe. Chạy:
//   flutter test integration_test/life_links_device_test.dart -d emulator-5554
// Dùng kho mã hóa thật của Android, mạng nơ-ron thật và giao diện thật. Dữ liệu
// nằm ở các tài khoản giả "thu_...", không gửi lên máy chủ. Nên chạy trên máy ảo
// chỉ đọc (-read-only) để không để lại gì.

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:quan_ly_ca_nhan/ai/habit_engine.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/late_risk.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_actions.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion_feedback.dart';
import 'package:quan_ly_ca_nhan/ai/task_money.dart';
import 'package:quan_ly_ca_nhan/ai/today_overview.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/screens/add_task_screen.dart';
import 'package:quan_ly_ca_nhan/screens/alarm_screen.dart';
import 'package:quan_ly_ca_nhan/screens/health_plan_screen.dart';
import 'package:quan_ly_ca_nhan/screens/learned_screen.dart';
import 'package:quan_ly_ca_nhan/screens/root_screen.dart';
import 'package:quan_ly_ca_nhan/services/alarm_service.dart';
import 'package:quan_ly_ca_nhan/services/notification_service.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';
import 'package:quan_ly_ca_nhan/widgets/record_expense_sheet.dart';

final _now = DateTime(2026, 12, 25, 9);
final _run = DateTime.now().millisecondsSinceEpoch;
var _id = 0;
var _user = 0;

TaskModel _task(
  String title, {
  DateTime? due,
  bool done = false,
  String category = 'work',
}) => TaskModel(
  id: 't${_id++}',
  title: title,
  createdAt: DateTime(2026, 12),
  dueDate: due,
  isCompleted: done,
  completedAt: done ? due : null,
  categoryId: category,
);

ExpenseModel _spend(
  DateTime date,
  int thousands,
  String note, {
  String category = 'bills',
  bool isIncome = false,
}) => ExpenseModel(
  id: 'e${_id++}',
  amount: thousands * 1000,
  categoryId: category,
  date: date,
  createdAt: date,
  note: note,
  isIncome: isIncome,
);

List<ExpenseModel> _monthly(
  String note,
  int day,
  List<int> thousands, {
  String category = 'bills',
  bool isIncome = false,
}) => [
  for (final (i, amount) in thousands.indexed)
    _spend(
      DateTime(2026, 12 - thousands.length + i, day),
      amount,
      note,
      category: category,
      isIncome: isIncome,
    ),
];

/// Lịch sử của một người dùng, đủ các kiểu chu kỳ.
List<ExpenseModel> _history() => [
  ..._monthly('Tiền điện', 20, [450, 470, 520]),
  ..._monthly('Tiền nước', 15, [110, 120, 130]),
  ..._monthly('Tiền trọ', 5, [2500, 2500, 2500]),
  ..._monthly('Internet Viettel', 10, [200, 200, 200]),
  ..._monthly('Học phí tiếng Anh', 5, [1500, 1500], category: 'education'),
  ..._monthly('Thuốc huyết áp', 20, [170, 180, 190], category: 'health'),
  ..._monthly('Cắt tóc', 12, [60, 60], category: 'other_expense'),
  ..._monthly('Phí gửi xe', 1, [100, 100], category: 'transport'),
  ..._monthly('Lương', 25, [12000, 12000], category: 'salary', isIncome: true),
  for (final (d, k) in [(4, 70), (11, 75), (18, 80)])
    _spend(DateTime(2026, 12, d), k, 'Đổ xăng', category: 'transport'),
  for (final (d, k) in [(17, 200), (20, 250), (22, 300)])
    _spend(DateTime(2026, 12, d), k, 'Đi chợ', category: 'food'),
];

const _profile = HealthProfile(
  heightCm: 170,
  weightKg: 65,
  age: 25,
  gender: HealthGender.undisclosed,
);

Future<void> _newUser() async {
  _user++;
  await LocalDb.switchUser('thu_${_run}_$_user');
  await ExpenseDb.switchUser('thu_${_run}_$_user');
  await SuggestionFeedback.reset();
}

/// Chạy hoạt ảnh và chờ ghi đĩa. Không dùng pumpAndSettle vì trang chính có
/// phần chạy liên tục.
Future<void> _settle(WidgetTester tester, [int ms = 700]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await _settle(tester, 150);
  await tester.tap(finder.first);
  await _settle(tester);
}

/// Mở app với dữ liệu cho trước. Việc nào cũng có hạn hôm nay.
Future<void> _open(
  WidgetTester tester, {
  List<String> tasks = const [],
  List<ExpenseModel> expenses = const [],
  int budget = 0,
  HealthProfile? profile,
}) async {
  await tester.pumpWidget(const SizedBox());
  await _newUser();
  final today = DateTime.now();
  for (final title in tasks) {
    await LocalDb.createTask(
      title: title,
      dueDate: DateTime(today.year, today.month, today.day, 23, 50),
    );
  }
  for (final e in expenses) {
    await ExpenseDb.putFromRemote(e);
  }
  if (budget > 0) {
    await SettingsService.setMonthlyBudget(budget);
  }
  if (profile != null) {
    await SettingsService.saveHealthProfile(profile);
  }
  await tester.pumpWidget(
    MaterialApp(key: UniqueKey(), home: const RootScreen()),
  );
  await _settle(tester);
}

/// Mở danh sách việc từ thẻ "Hôm nay" rồi tích xong việc đầu.
Future<void> _complete(WidgetTester tester) async {
  await _tap(tester, find.textContaining(RegExp(r'Hôm nay: \d+/\d+ việc')));
  await tester.tap(find.byType(Checkbox).first);
  await _settle(tester);
}

/// Lịch sử tính từ hôm nay thật, vì giao diện dùng đồng hồ của máy.
List<ExpenseModel> _recentBills(String note, List<int> thousands) {
  final today = DateTime.now();
  return [
    for (final (i, k) in thousands.indexed)
      _spend(today.subtract(Duration(days: 30 * (i + 1))), k, note),
  ];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocalDb.init(userId: 'thu_$_run');
    await ExpenseDb.switchUser('thu_$_run');
    await SuggestionFeedback.init();
    await SentenceModel.load();
  });

  group('A. Tên việc có số tiền', () {
    // (tên việc, nghìn đồng, là khoản thu, nhóm; null là không kiểm nhóm)
    for (final (title, k, isIncome, category) in [
      ('Đóng tiền điện 500k', 500, false, 'bills'),
      ('Đóng tiền nước 150 nghìn', 150, false, 'bills'),
      ('Trả tiền trọ 2tr5', 2500, false, 'bills'),
      ('dong tien mang 220k', 220, false, 'bills'),
      ('Mua giày 1,2 triệu', 1200, false, 'shopping'),
      ('Đổ xăng 80k', 80, false, 'transport'),
      ('Mua thuốc 95k', 95, false, 'health'),
      ('Nộp học phí 12 triệu', 12000, false, 'education'),
      ('Ăn tối với Lan 300k', 300, false, 'food'),
      ('Mua vé máy bay 2 triệu rưỡi', 2500, false, null),
      ('Nhận lương 15tr', 15000, true, 'salary'),
      ('Mua quà sinh nhật 450.000đ', 450, false, null),
      ('Sửa xe 350k', 350, false, 'transport'),
      ('Trả nợ anh Tuấn 1tr', 1000, false, null),
      ('Xem phim 180k', 180, false, 'entertainment'),
      ('Đi Grab ra sân bay 250k', 250, false, 'transport'),
      ('Đóng bảo hiểm 1.500.000 đồng', 1500, false, null),
      ('Cà phê với khách 120k', 120, false, 'food'),
      ('Mua sách tiếng Nhật 210k', 210, false, 'education'),
      ('Khám răng 600 nghìn', 600, false, 'health'),
      ('Mua gạo 25 cân 450k', 450, false, 'food'),
      ('Đặt cọc phòng 1tr5', 1500, false, null),
      ('Nạp điện thoại 100k', 100, false, 'bills'),
      ('Mua 2 vé xem phim 200k', 200, false, 'entertainment'),
      ('Trả tiền taxi 95 ngàn', 95, false, 'transport'),
      ('Nhận thưởng tết 5tr', 5000, true, 'bonus'),
      ('Mua vở cho con 60k', 60, false, null),
      ('Đóng tiền internet 199.000', 199, false, 'bills'),
      ('Uống trà sữa 45k', 45, false, 'food'),
    ]) {
      testWidgets(title, (_) async {
        final offer = TaskMoney.suggest(
          _task(title),
          history: const [],
          now: _now,
        );
        expect(offer?.amount, k * 1000);
        expect(offer?.isIncome, isIncome);
        if (category != null) {
          expect(offer?.categoryId, category);
        }
      });
    }
  });

  group('B. Đoán từ các lần trước', () {
    for (final (title, k) in [
      ('Đóng tiền điện', 470),
      ('Đóng tiền điện tháng 12', 470),
      ('Thanh toán hóa đơn điện', 470),
      ('dong tien dien', 470),
      ('Nhớ đóng tiền điện', 470),
      ('Nộp tiền điện tháng này', 470),
      ('ĐÓNG TIỀN ĐIỆN', 470),
      ('Trả tiền nước', 120),
      ('Đóng tiền nước T12', 120),
      ('tra tien nuoc', 120),
      ('Đóng tiền trọ', 2500),
      ('Trả tiền trọ tháng 12', 2500),
      ('Chuyển khoản tiền trọ', 2500),
      ('Đóng internet Viettel', 200),
      ('Thanh toán Internet Viettel', 200),
      ('Đóng học phí tiếng Anh', 1500),
      ('Nộp học phí tiếng Anh', 1500),
      ('Mua thuốc huyết áp', 180),
      ('Lấy thuốc huyết áp cho mẹ', 180),
      ('Cắt tóc', 60),
      ('Đi cắt tóc', 60),
      ('Đóng phí gửi xe', 100),
      ('Đổ xăng', 75),
      ('Đi đổ xăng', 75),
      ('Đi chợ', 250),
      ('Đi chợ cuối tuần', 250),
      ('Nhận lương', 12000),
      ('Lấy lương tháng 12', 12000),
      ('Đóng tiền nước đầu tháng', 120),
      ('di do xang', 75),
      ('Mua thuốc huyết áp tháng 12', 180),
    ]) {
      testWidgets(title, (_) async {
        final offer = TaskMoney.suggest(
          _task(title),
          history: _history(),
          now: _now,
        );
        expect(offer?.amount, k * 1000);
        expect(offer?.pastAmounts, isNotEmpty);
      });
    }
  });

  group('C. Không được hỏi', () {
    for (final title in [
      'Họp phụ huynh',
      'Gọi thợ sửa điện',
      'Mua điện thoại',
      'Tắt điện trước khi đi',
      'Gọi điện cho sếp',
      'Uống đủ nước',
      'Thay nước bể cá',
      'Đi nước ngoài',
      'Học tiếng Anh',
      'Luyện nghe tiếng Anh',
      'Dạy con tiếng Anh',
      'Dọn phòng trọ',
      'Tìm phòng trọ mới',
      'Đo huyết áp',
      'Tái khám huyết áp',
      'Gội đầu',
      'Rửa xe',
      'Lấy xe ở bãi',
      'Gửi thư cho khách',
      'Gửi báo cáo 12',
      'Hỏi giá xe máy 40tr',
      'So sánh laptop 20tr và 25tr',
      'Họp lúc 9h phòng 500',
      'Chạy 5km',
      'Đọc 30 trang sách',
      'Bàn về lương thưởng',
      'Chờ mẹ ở cổng',
      'Cho mèo ăn',
      'Nộp đơn xin nghỉ',
      'Trả sách thư viện',
      'Mua vé cho mẹ',
      'Viết báo cáo tháng 12',
      'Rút tiền mặt 2tr',
      'Lập ngân sách 10tr',
      'Học thuộc 50 từ tiếng Anh',
      'Thi tiếng Anh',
      'Sửa đường nước',
      'Đón con lúc 5h',
      'Họp chợ phiên',
      'Tập yoga 45 phút',
      'Gọi cho chủ trọ',
      'Kiểm tra lương',
    ]) {
      testWidgets(title, (_) async {
        expect(
          TaskMoney.suggest(_task(title), history: _history(), now: _now),
          isNull,
        );
      });
    }
  });

  group('D. Học khi nào nên im lặng (kho mã hóa thật)', () {
    TaskExpense? ask(String title) =>
        TaskMoney.suggest(_task(title), history: _history(), now: _now);
    setUp(_newUser);

    testWidgets('bỏ qua 1, 2 lần vẫn hỏi, 3 lần thì thôi', (_) async {
      for (var i = 1; i <= 3; i++) {
        await TaskMoney.answered('Đóng tiền điện', recorded: false);
        expect(ask('Đóng tiền điện'), i < 3 ? isNotNull : isNull);
      }
    });
    testWidgets('cách gọi khác của cùng việc cũng thôi hỏi', (_) async {
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Đóng tiền điện', recorded: false);
      }
      expect(ask('Trả tiền điện tháng 12'), isNull);
    });
    testWidgets('gõ không dấu cũng thôi hỏi', (_) async {
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Đóng tiền điện', recorded: false);
      }
      expect(ask('dong tien dien'), isNull);
    });
    testWidgets('việc khác vẫn hỏi', (_) async {
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Đóng tiền điện', recorded: false);
      }
      expect(ask('Đóng tiền nước'), isNotNull);
    });
    testWidgets('ghi một lần thì đếm lại từ đầu', (_) async {
      await TaskMoney.answered('Cắt tóc', recorded: false);
      await TaskMoney.answered('Cắt tóc', recorded: false);
      await TaskMoney.answered('Cắt tóc', recorded: true);
      await TaskMoney.answered('Cắt tóc', recorded: false);
      expect(ask('Cắt tóc'), isNotNull);
      expect(TaskMoney.skips('Cắt tóc'), 1);
    });
    testWidgets('đổi tài khoản rồi quay lại vẫn nhớ', (_) async {
      final mine = 'thu_${_run}_$_user';
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Đi chợ', recorded: false);
      }
      await LocalDb.switchUser('thu_${_run}_khac');
      expect(ask('Đi chợ'), isNotNull, reason: 'người khác không bị ảnh hưởng');
      await LocalDb.switchUser(mine);
      expect(ask('Đi chợ'), isNull);
    });
    testWidgets('có số tiền mà đã bị bỏ qua ba lần cũng thôi hỏi', (_) async {
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Mua trà sữa 50k', recorded: false);
      }
      expect(ask('Mua trà sữa 45k'), isNull);
    });
    testWidgets('danh sách đã thôi hỏi chỉ gồm việc đủ ba lần', (_) async {
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Đi chợ', recorded: false);
      }
      await TaskMoney.answered('Cắt tóc', recorded: false);
      expect(TaskMoney.silenced().map((l) => l.text), ['chợ']);
    });
  });

  group('E. Nhắc khoản trả hằng tháng', () {
    List<Suggestion> bills(
      List<ExpenseModel> expenses, {
      List<TaskModel> tasks = const [],
      DateTime? at,
    }) => HabitEngine.financeSuggestions(
      HabitInput(now: at ?? _now, expenses: expenses, tasks: tasks),
    ).where((s) => s.type == SuggestionType.billReminder).toList();

    // (ghi chú, ngày trả, tên việc, ngày nhắc)
    for (final (note, day, title, due) in [
      ('Tiền điện', 20, 'Đóng tiền điện', DateTime(2027, 1, 20, 9)),
      ('tiền nước', 28, 'Đóng tiền nước', DateTime(2026, 12, 28, 9)),
      ('Tiền trọ tháng 11', 5, 'Đóng tiền trọ', DateTime(2027, 1, 5, 9)),
      (
        'Internet Viettel',
        26,
        'Trả Internet Viettel',
        DateTime(2026, 12, 26, 9),
      ),
      ('Đóng học phí', 30, 'Đóng học phí', DateTime(2026, 12, 30, 9)),
      ('Spotify', 27, 'Trả Spotify', DateTime(2026, 12, 27, 9)),
      ('Trả góp xe', 25, 'Trả góp xe', DateTime(2027, 1, 25, 9)),
      (
        'Mua thẻ tháng xe buýt',
        29,
        'Mua thẻ tháng xe buýt',
        DateTime(2026, 12, 29, 9),
      ),
    ]) {
      testWidgets('$note ngày $day', (_) async {
        final found = bills(_monthly(note, day, [300, 300, 300]));
        final action = found.single.action as AddBillTaskAction;
        expect(action.title, title);
        expect(action.dueDate, due);
      });
    }

    testWidgets('mới trả hai tháng thì chưa nhắc', (_) async {
      expect(bills(_monthly('Tiền điện', 20, [450, 470])), isEmpty);
    });
    testWidgets('mua nhiều lần mỗi tháng thì không phải hóa đơn', (_) async {
      expect(
        bills([
          for (final day in [2, 9, 16])
            ..._monthly('Đổ xăng', day, [70, 70, 70]),
        ]),
        isEmpty,
      );
    });
    testWidgets('đã có việc nhắc tên khác một chút thì thôi', (_) async {
      expect(
        bills(
          _monthly('Tiền điện', 20, [450, 470, 520]),
          tasks: [_task('Thanh toán tiền điện')],
        ),
        isEmpty,
      );
    });
    testWidgets('việc nhắc cũ đã xong thì vẫn đề nghị', (_) async {
      expect(
        bills(
          _monthly('Tiền điện', 20, [450, 470, 520]),
          tasks: [_task('Đóng tiền điện', due: _now, done: true)],
        ),
        hasLength(1),
      );
    });
    testWidgets('khoản thu không bị coi là hóa đơn', (_) async {
      expect(
        bills(_monthly('Lương', 25, [9000, 9000, 9000], isIncome: true)),
        isEmpty,
      );
    });
    testWidgets('ngày 31 rơi vào tháng 2 thì lấy ngày cuối tháng', (_) async {
      final found = bills([
        _spend(DateTime(2026, 11, 30), 90, 'Netflix'),
        _spend(DateTime(2026, 12, 31), 90, 'Netflix'),
        _spend(DateTime(2027, 1, 31), 90, 'Netflix'),
      ], at: DateTime(2027, 2, 10));
      expect(
        (found.single.action as AddBillTaskAction).dueDate,
        DateTime(2027, 2, 28, 9),
      );
    });
    testWidgets('áp dụng thì tạo đúng một việc lặp hằng tháng', (_) async {
      await _newUser();
      final found = bills(_monthly('Tiền điện', 20, [450, 470, 520]));
      await applySuggestionAction(found.single.action!);
      final task = LocalDb.getAllTasks().single;
      expect(task.title, 'Đóng tiền điện');
      expect(task.recurrenceType, TaskRecurrence.monthly.index);
    });
    testWidgets('xong việc nhắc thì sinh việc tháng sau', (_) async {
      await _newUser();
      final found = bills(_monthly('Tiền nước', 28, [110, 120, 130]));
      await applySuggestionAction(found.single.action!);
      await LocalDb.toggleCompleted(LocalDb.getAllTasks().single.id);
      final next = LocalDb.getAllTasks().singleWhere((t) => !t.isCompleted);
      expect(next.dueDate, DateTime(2027, 1, 28, 9));
    });
  });

  group('F. Số liệu thẻ "Hôm nay"', () {
    TodayOverview of({
      List<TaskModel> tasks = const [],
      List<ExpenseModel> expenses = const [],
      int budget = 0,
      HealthProfile? profile,
      LateRiskModel? model,
      DateTime? at,
    }) => TodayOverview.of(
      LifeData(
        tasks: tasks,
        expenses: expenses,
        monthlyBudget: budget,
        profile: profile,
        now: at ?? _now,
      ),
      lateModel: model,
    );
    ExpenseModel food(int day, int k) =>
        _spend(DateTime(2026, 12, day), k, 'Ăn', category: 'food');

    // Còn 7 ngày (25 đến 31). (đã chi trước, chi hôm nay, ngân sách, còn nên chi)
    for (final (before, today, budget, left) in [
      (0, 0, 700, 100),
      (0, 40, 700, 60),
      (0, 100, 700, 0),
      (0, 170, 700, -70),
      (1300, 0, 2000, 100),
      (2000, 0, 2000, 0),
      (2700, 0, 2000, -100),
    ]) {
      testWidgets('chi $before, hôm nay $today, ngân sách $budget', (_) async {
        final result = of(
          expenses: [
            // Rải đều để không bị coi là khoản lớn một lần.
            if (before > 0)
              for (var day = 5; day < 25; day++) food(day, before ~/ 20),
            if (today > 0) food(25, today),
          ],
          budget: budget * 1000,
        );
        expect(result.canSpend, left * 1000);
      });
    }

    testWidgets('chưa đặt ngân sách thì không đoán', (_) async {
      expect(of(expenses: [food(25, 40)]).canSpend, isNull);
    });
    testWidgets('chừa tiền trọ chưa trả', (_) async {
      expect(
        of(
          expenses: _monthly('Tiền trọ', 28, [3000, 3000, 3000]),
          budget: 3700000,
        ).canSpend,
        100000,
      );
    });
    testWidgets('khoản thu không tính là chi', (_) async {
      final result = of(
        expenses: [_spend(_now, 5000, 'Lương', isIncome: true)],
        budget: 700000,
      );
      expect(result.spentToday, 0);
      expect(result.canSpend, 100000);
    });
    testWidgets('chi tháng trước không ảnh hưởng', (_) async {
      expect(
        of(
          expenses: [_spend(DateTime(2026, 11, 25), 900, 'Mua áo')],
          budget: 700000,
        ).canSpend,
        100000,
      );
    });
    testWidgets('ngày cuối tháng dùng hết phần còn lại', (_) async {
      expect(
        of(budget: 300000, at: DateTime(2026, 12, 31, 22)).canSpend,
        300000,
      );
    });
    testWidgets('chỉ đếm việc có hạn hôm nay', (_) async {
      final result = of(
        tasks: [
          _task('a', due: DateTime(2026, 12, 25, 8), done: true),
          _task('b', due: DateTime(2026, 12, 25, 23, 59)),
          _task('c', due: DateTime(2026, 12, 26)),
          _task('d'),
        ],
      );
      expect((result.done, result.total), (1, 2));
    });
    testWidgets('hai buổi tập thì hiện buổi chưa xong', (_) async {
      final result = of(
        tasks: [
          _task('Tập luyện: Đi bộ', due: DateTime(2026, 12, 25, 6), done: true),
          _task('Tập luyện: Yoga', due: DateTime(2026, 12, 25, 18)),
        ],
      );
      expect(result.workout?.title, 'Tập luyện: Yoga');
    });
    testWidgets('lộ trình 3 buổi thì 3 ngày có hoạt động', (_) async {
      final planned = [
        for (var d = 21; d <= 27; d++)
          of(profile: _profile, at: DateTime(2026, 12, d)).plannedActivity,
      ];
      expect(planned.whereType<String>(), hasLength(3));
    });

    List<TaskModel> lateStudy() => [
      for (var i = 0; i < 40; i++)
        TaskModel(
          id: 'h$i',
          title: 'Việc $i',
          createdAt: DateTime(2026, 9).add(Duration(days: i * 2 - 3)),
          dueDate: DateTime(2026, 9, 1, 15).add(Duration(days: i * 2)),
          categoryId: i.isEven ? 'study' : 'work',
          isCompleted: true,
          completedAt: DateTime(
            2026,
            9,
            1,
            i.isEven ? 20 : 10,
          ).add(Duration(days: i * 2)),
        ),
    ];
    for (final (name, due, category, expected) in [
      ('ngày mai', DateTime(2026, 12, 26, 15), 'study', true),
      ('việc nhóm hay đúng hạn', DateTime(2026, 12, 26, 15), 'work', false),
      ('còn hai tuần', DateTime(2027, 1, 8, 15), 'study', false),
      ('đã quá hạn', DateTime(2026, 12, 24, 15), 'study', false),
    ]) {
      testWidgets('dễ trễ: $name', (_) async {
        final tasks = [
          ...lateStudy(),
          _task('Nộp bài', due: due, category: category),
        ];
        final result = of(
          tasks: tasks,
          model: LateRiskModel.train(tasks, _now),
        );
        expect(result.risky?.$1.title, expected ? 'Nộp bài' : null);
      });
    }
  });

  group('G. Trợ lý vẫn hiểu đúng', () {
    final tasks = [
      _task('Họp nhóm', due: DateTime(2026, 12, 26, 15)),
      _task('Nộp báo cáo', due: DateTime(2026, 12, 28, 17)),
    ];
    ScheduleReply ask(String text) => ScheduleChat.reply(
      text,
      tasks,
      now: _now,
      history: const [],
      data: LifeData(tasks: tasks, expenses: const [], now: _now),
    );

    for (final (text, contained) in [
      ('sáng nay ăn phở 45k', '45.000'),
      ('mua áo mưa 60 nghìn', '60.000'),
      ('mẹ gửi 3 triệu', '3.000.000'),
      ('chuyển khoản cho em 500k', '500.000'),
      ('thêm đi khám mắt 9h mai', 'khám mắt'),
      ('nhắc tôi gọi thợ điện lúc 14h mai', 'thợ điện'),
      ('dời họp nhóm sang thứ 2 9h', 'Họp nhóm'),
      ('đổi lịch nộp báo cáo sang 30/12 10h', 'Nộp báo cáo'),
      ('hủy họp nhóm', 'Họp nhóm'),
      ('thôi không họp nhóm nữa', 'Họp nhóm'),
      ('trưa nay ăn bún chả hết 55k', '55.000'),
      ('được thưởng 2tr', '2.000.000'),
    ]) {
      testWidgets(text, (_) async {
        final reply = ask(text);
        expect(reply.action, isNotNull, reason: reply.text);
        expect(reply.text, contains(contained));
      });
    }
    for (final text in [
      'đừng hủy nộp báo cáo',
      'laptop 20tr có đắt không',
      'định mua xe 40tr',
      'mai có việc gì',
      'tuần này chi bao nhiêu',
      'mình nặng 68 ký',
      'còn mấy ngày đến họp nhóm',
      'nộp báo cáo lúc nào',
      'đừng dời họp nhóm',
      'tháng này còn bao nhiêu tiền',
    ]) {
      testWidgets('$text (không được tự làm gì)', (_) async {
        expect(ask(text).action, isNull);
      });
    }
  });

  group('H. Bấm trên giao diện thật', () {
    setUpAll(() async {
      // Trang chính hẹn nhắc việc, nên cần bộ thông báo thật.
      try {
        await NotificationService.init().timeout(const Duration(seconds: 5));
      } on Object {
        // Chưa cấp quyền thông báo cũng không ảnh hưởng các ca dưới đây.
      }
    });

    for (final (title, k) in [
      ('Đóng tiền điện 500k', 500),
      ('Mua giày 1,2 triệu', 1200),
      ('Đổ xăng 80k', 80),
      ('dong tien mang 220k', 220),
    ]) {
      testWidgets('xong "$title" rồi ghi', (tester) async {
        await _open(tester, tasks: [title]);
        await _complete(tester);
        expect(find.byType(RecordExpenseSheet), findsOneWidget);
        expect(ExpenseDb.getAll(), isEmpty);
        await _tap(tester, find.text('Ghi chi'));
        expect(ExpenseDb.getAll().single.amount, k * 1000);
        expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      });
    }

    testWidgets('đoán từ lần trước, hiện căn cứ', (tester) async {
      await _open(
        tester,
        tasks: ['Đóng tiền điện'],
        expenses: _recentBills('Tiền điện', [520, 470, 450]),
      );
      await _complete(tester);
      expect(find.textContaining('520k, 470k, 450k'), findsOneWidget);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll(), hasLength(4));
      expect(
        ExpenseDb.getAll()
            .where((e) => e.note == 'Đóng tiền điện')
            .single
            .amount,
        470000,
      );
    });
    testWidgets('khoản thu có nút Ghi thu', (tester) async {
      await _open(tester, tasks: ['Nhận lương 15tr']);
      await _complete(tester);
      await _tap(tester, find.text('Ghi thu'));
      expect(ExpenseDb.getAll().single.isIncome, isTrue);
    });
    testWidgets('sửa số tiền trước khi ghi', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(RecordExpenseSheet),
          matching: find.byType(TextField),
        ),
        '487000',
      );
      await _settle(tester);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll().single.amount, 487000);
    });
    testWidgets('đổi nhóm trước khi ghi', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await _tap(tester, find.byType(DropdownButtonFormField<String>));
      await tester.tap(find.text('Mua sắm').last);
      await _settle(tester);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll().single.categoryId, 'shopping');
    });
    testWidgets('xóa trống số tiền thì không ghi được', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(RecordExpenseSheet),
          matching: find.byType(TextField),
        ),
        '',
      );
      await _settle(tester);
      await tester.tap(find.text('Ghi chi'));
      await _settle(tester);
      expect(ExpenseDb.getAll(), isEmpty);
    });
    testWidgets('không ghi thì việc vẫn xong', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await _tap(tester, find.text('Không ghi'));
      expect(ExpenseDb.getAll(), isEmpty);
      expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      expect(TaskMoney.skips('Đóng tiền điện'), 1);
    });
    testWidgets('chạm ra ngoài thì không tính là từ chối', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await tester.tapAt(const Offset(200, 60));
      await _settle(tester);
      expect(find.byType(RecordExpenseSheet), findsNothing);
      expect(TaskMoney.skips('Đóng tiền điện'), 0);
    });
    testWidgets('từ chối ba lần thì lần thứ tư không hỏi', (tester) async {
      await _open(
        tester,
        tasks: [for (var i = 0; i < 4; i++) 'Đóng tiền điện 500k'],
      );
      await _tap(tester, find.textContaining('Hôm nay: 0/4 việc'));
      for (var i = 0; i < 4; i++) {
        final open = find.byWidgetPredicate(
          (w) => w is Checkbox && w.value == false,
        );
        await _tap(tester, open);
        expect(
          find.byType(RecordExpenseSheet),
          i < 3 ? findsOneWidget : findsNothing,
          reason: 'lần ${i + 1}',
        );
        if (i < 3) {
          await _tap(tester, find.text('Không ghi'));
        }
      }
    });
    testWidgets('hoàn tác gỡ cả việc lẫn khoản chi', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll(), hasLength(1));
      await tester.tap(find.text('Hoàn tác'));
      await _settle(tester);
      expect(ExpenseDb.getAll(), isEmpty);
      expect(LocalDb.getAllTasks().single.isCompleted, isFalse);
    });
    testWidgets('bỏ tích rồi tích lại không ghi hai lần', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await _tap(tester, find.text('Ghi chi'));
      await tester.tap(find.byType(Checkbox).first);
      await _settle(tester);
      expect(LocalDb.getAllTasks().single.isCompleted, isFalse);
      await tester.tap(find.byType(Checkbox).first);
      await _settle(tester);
      expect(find.byType(RecordExpenseSheet), findsNothing);
      expect(ExpenseDb.getAll(), hasLength(1));
    });
    for (final title in [
      'Họp phụ huynh',
      'Mua điện thoại',
      'Hỏi giá tivi 9tr',
    ]) {
      testWidgets('xong "$title" thì không hỏi', (tester) async {
        await _open(tester, tasks: [title]);
        await _complete(tester);
        expect(find.byType(RecordExpenseSheet), findsNothing);
        expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      });
    }
    testWidgets('mở lại app vẫn còn khoản đã ghi', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await _complete(tester);
      await _tap(tester, find.text('Ghi chi'));
      await tester.pumpWidget(const SizedBox());
      await LocalDb.switchUser('thu_${_run}_khac');
      await ExpenseDb.switchUser('thu_${_run}_khac');
      expect(ExpenseDb.getAll(), isEmpty, reason: 'tài khoản khác không thấy');
      await LocalDb.switchUser('thu_${_run}_$_user');
      await ExpenseDb.switchUser('thu_${_run}_$_user');
      await tester.pumpWidget(
        MaterialApp(key: UniqueKey(), home: const RootScreen()),
      );
      await _settle(tester);
      expect(find.textContaining('Hôm nay đã chi 500.000'), findsOneWidget);
    });
    testWidgets('trả tiền rồi, việc trùng tên không hỏi lại', (tester) async {
      await _open(
        tester,
        tasks: ['Đóng tiền điện'],
        expenses: [
          ..._recentBills('Tiền điện', [520, 470, 450]),
          _spend(DateTime.now(), 480, 'Tiền điện'),
        ],
      );
      await _complete(tester);
      expect(find.byType(RecordExpenseSheet), findsNothing);
    });
    testWidgets('khoản quá một tỉ vẫn hiện đủ', (tester) async {
      await _open(tester, tasks: ['Mua nhà 2 tỷ']);
      await _complete(tester);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll().single.amount, 2000000000);
      expect(tester.takeException(), isNull);
    });
    testWidgets('tắt gợi ý thông minh thì không hỏi', (tester) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await SettingsService.setSmartSuggestions(false);
      await _complete(tester);
      final asked = find.byType(RecordExpenseSheet).evaluate().isNotEmpty;
      await SettingsService.setSmartSuggestions(true);
      expect(asked, isFalse);
    });

    testWidgets('thẻ khi chưa có gì', (tester) async {
      await _open(tester);
      expect(find.text('Hôm nay chưa có việc nào'), findsOneWidget);
      expect(find.text('Hôm nay chưa ghi khoản chi nào'), findsOneWidget);
      expect(find.text('Chưa có lộ trình vận động'), findsOneWidget);
    });
    testWidgets('thẻ hiện còn nên chi bao nhiêu', (tester) async {
      final now = DateTime.now();
      final days = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
      await _open(tester, budget: 50000 * days);
      expect(find.text('Hôm nay còn nên chi 50.000 đ'), findsOneWidget);
    });
    testWidgets('chi quá mức thì cảnh báo', (tester) async {
      final now = DateTime.now();
      final days = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
      await _open(
        tester,
        budget: 50000 * days,
        expenses: [_spend(now, 70, 'Ăn', category: 'food')],
      );
      expect(find.text('Hôm nay đã chi quá 20.000 đ'), findsOneWidget);
    });
    testWidgets('ghi khoản mới thì thẻ đổi ngay', (tester) async {
      await _open(tester);
      await ExpenseDb.add(
        amount: 35000,
        isIncome: false,
        categoryId: 'food',
        date: DateTime.now(),
        note: 'Phở',
      );
      await _settle(tester);
      expect(find.textContaining('Hôm nay đã chi 35.000'), findsOneWidget);
    });
    testWidgets('bấm dòng tiền thì sang tab Chi tiêu', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Hôm nay chưa ghi khoản chi nào'));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
    });
    testWidgets('đặt ngân sách ở Chi tiêu thì thẻ đổi theo', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Hôm nay chưa ghi khoản chi nào'));
      await _tap(tester, find.byTooltip('Ngân sách tháng'));
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '3100000',
      );
      await _settle(tester);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(SettingsService.monthlyBudget, 3100000);
      await _tap(tester, find.text('Công việc').last);
      expect(find.textContaining('Hôm nay còn nên chi'), findsOneWidget);
    });
    testWidgets('bấm dòng sức khỏe thì mở lộ trình', (tester) async {
      await _open(tester);
      await _tap(tester, find.text('Chưa có lộ trình vận động'));
      expect(find.byType(HealthPlanScreen), findsOneWidget);
    });
    testWidgets('bấm buổi tập thì mở việc đó', (tester) async {
      await _open(tester, tasks: ['Tập luyện: Đi bộ nhanh']);
      await _tap(tester, find.text('Tập lúc 23:50: Đi bộ nhanh'));
      expect(find.byType(AddTaskScreen), findsOneWidget);
    });
    testWidgets('xong hết việc thì thẻ báo xong', (tester) async {
      await _open(tester, tasks: ['Họp phụ huynh']);
      await _complete(tester);
      expect(find.text('Hôm nay: 1/1 việc'), findsOneWidget);
    });
    testWidgets('gợi ý nhắc hóa đơn ở tab Chi tiêu tạo được việc', (
      tester,
    ) async {
      final now = DateTime.now();
      await _open(
        tester,
        budget: 90000000,
        expenses: [
          for (var back = 1; back <= 3; back++)
            _spend(DateTime(now.year, now.month - back, 15), 200, 'Tiền mạng'),
        ],
      );
      await _tap(tester, find.text('Chi tiêu').last);
      expect(find.text('Nhắc "Đóng tiền mạng" mỗi tháng?'), findsOneWidget);
      await _tap(tester, find.text('Tạo việc nhắc'));
      expect(LocalDb.getAllTasks().single.title, 'Đóng tiền mạng');
      expect(find.text('Nhắc "Đóng tiền mạng" mỗi tháng?'), findsNothing);
    });
    testWidgets('màn "App đã học gì" bật lại việc đã thôi hỏi', (tester) async {
      await _open(tester);
      for (var i = 0; i < 3; i++) {
        await TaskMoney.answered('Đóng tiền điện', recorded: false);
      }
      await tester.pumpWidget(const MaterialApp(home: LearnedScreen()));
      await _settle(tester);
      final row = find.widgetWithText(ListTile, '"điện"');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(
        find.descendant(of: row, matching: find.byTooltip('Quên')),
      );
      await _settle(tester);
      expect(TaskMoney.skips('Đóng tiền điện'), 0);
      expect(row, findsNothing);
    });
    testWidgets('chữ to 1,5 lần không tràn', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, tasks: ['Đóng tiền điện 500k'], budget: 700000);
      await _complete(tester);
      expect(find.byType(RecordExpenseSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('I. Vòng phản biện 5', () {
    final tasks = [_task('Họp nhóm', due: DateTime(2026, 12, 26, 15))];
    ScheduleReply ask(String text) => ScheduleChat.reply(
      text,
      tasks,
      now: _now,
      history: const [],
      data: LifeData(tasks: tasks, expenses: const [], now: _now),
    );

    for (final text in [
      'khoan hủy họp nhóm',
      'ai bảo hủy họp nhóm',
      'họp nhóm vẫn giữ nguyên',
      'đừng có mà hủy họp nhóm',
      'chưa trả tiền điện 500k',
      'suýt mua áo 300k',
      'để dành 5tr mua xe',
      'áo 300k đắt quá',
      'hôm nay mệt quá',
      'mình 25 tuổi',
      'tối qua ngủ 5 tiếng',
      'sáng nay dậy trễ',
    ]) {
      testWidgets('$text (không được tự làm gì)', (_) async {
        expect(ask(text).action, isNull);
      });
    }
    for (final text in ['vay Nam 2tr', 'bố cho 1tr']) {
      testWidgets('$text (tiền vào)', (_) async {
        expect(ask(text).action?.money?.isIncome, isTrue);
      });
    }
    testWidgets('xoá họp nhóm (kiểu bỏ dấu cũ)', (_) async {
      expect(ask('xoá họp nhóm').action, isNotNull);
    });

    for (final title in [
      'Đi bộ 10000 bước',
      'Báo cáo doanh thu 500 triệu',
      'Đọc hợp đồng 1 tỷ',
    ]) {
      testWidgets('xong "$title" thì không hỏi', (tester) async {
        await _open(tester, tasks: [title]);
        await _complete(tester);
        expect(find.byType(RecordExpenseSheet), findsNothing);
        expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      });
    }

    /// Bấm "Hoàn thành" trên thông báo khi app không ở trang chính.
    Future<void> completeFromNotification(String user) async {
      NotificationService.setUser(user);
      await NotificationService.recordCompletion(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: completeTaskActionId,
          payload: '$user|${LocalDb.getAllTasks().single.id}',
        ),
      );
    }

    testWidgets('xong từ nút trên thông báo thì mở app được hỏi', (
      tester,
    ) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      await completeFromNotification('thu_${_run}_$_user');
      expect(LocalDb.getAllTasks().single.isCompleted, isFalse);
      await NotificationService.applyPendingCompletions();
      await _settle(tester);
      expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll().single.amount, 500000);
    });
    testWidgets('xong việc thường từ thông báo thì không hỏi', (tester) async {
      await _open(tester, tasks: ['Họp phụ huynh']);
      await completeFromNotification('thu_${_run}_$_user');
      await NotificationService.applyPendingCompletions();
      await _settle(tester);
      expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      expect(find.byType(RecordExpenseSheet), findsNothing);
    });
    testWidgets('xong từ màn hình báo thức đang kêu thì được hỏi', (
      tester,
    ) async {
      await _open(tester, tasks: ['Đóng tiền điện 500k']);
      final at = DateTime.now().add(const Duration(seconds: 2));
      await AlarmService.init();
      await AlarmService.schedule(
        id: 987654,
        at: at,
        title: 'Đóng tiền điện 500k',
        body: 'Đến hạn',
        taskId: LocalDb.getAllTasks().single.id,
        priority: TaskPriority.high,
      );
      final ringing = await AlarmService.ringing
          .firstWhere((alarms) => alarms.isNotEmpty)
          .timeout(const Duration(seconds: 15));
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => AlarmScreen(alarm: ringing.first),
            ),
          );
      await _settle(tester);
      await _tap(tester, find.text('Tắt và đánh dấu đã hoàn thành'));
      await _settle(tester, 1500);
      expect(LocalDb.getAllTasks().single.isCompleted, isTrue);
      expect(find.byType(AlarmScreen), findsNothing);
      await _tap(tester, find.text('Ghi chi'));
      expect(ExpenseDb.getAll().single.amount, 500000);
    });
    testWidgets('báo đã thôi trả tiền trọ cũ thì không chừa nữa', (
      tester,
    ) async {
      final now = DateTime.now();
      await _open(
        tester,
        budget: 9000000,
        expenses: [
          for (var back = 1; back <= 3; back++)
            _spend(DateTime(now.year, now.month - back, 5), 3000, 'Tien tro'),
        ],
      );
      expect(find.textContaining('Đã chừa 3.000.000'), findsOneWidget);
      await _tap(tester, find.text('Xem khoản đã chừa'));
      await _tap(tester, find.text('Đã thôi trả'));
      await tester.tapAt(const Offset(200, 60));
      await _settle(tester);
      expect(find.textContaining('Đã chừa'), findsNothing);
    });
  });
}
