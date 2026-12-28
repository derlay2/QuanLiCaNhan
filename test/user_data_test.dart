import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/database/expense_db.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/database/secure_boxes.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/services/backup_service.dart';
import 'package:quan_ly_ca_nhan/services/habit_repository.dart';
import 'package:quan_ly_ca_nhan/services/schedule_action_runner.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';
import 'package:quan_ly_ca_nhan/utils/backup_codec.dart';
import 'package:quan_ly_ca_nhan/utils/sync_clock.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';

import 'test_helpers.dart';

const _profile = HealthProfile(
  heightCm: 170,
  weightKg: 65,
  age: 30,
  gender: HealthGender.man,
);

Future<void> _switchTo(String? uid) async {
  await LocalDb.switchUser(uid);
  await ExpenseDb.switchUser(uid);
}

void main() {
  late Directory dir;

  setUpAll(() async {
    useMemoryKeyStore();
    dir = Directory.systemTemp.createTempSync('user_data_test_');
    await LocalDb.init(path: dir.path);
    await ExpenseDb.switchUser(null);
  });

  tearDown(() {
    LocalDb.onTaskChanged = null;
    LocalDb.onTaskDeleted = null;
    ExpenseDb.onChanged = null;
    ExpenseDb.onDeleted = null;
  });

  test('ho so, ngan sach va thoi quen tach rieng theo tai khoan', () async {
    await _switchTo('an');
    await SettingsService.setMonthlyBudget(5000000);
    await SettingsService.saveHealthProfile(_profile);
    await HabitRepository.add('Uống nước');

    await _switchTo('binh');
    expect(SettingsService.monthlyBudget, 0);
    expect(SettingsService.healthProfile, isNull);
    expect(HabitRepository.habits.value, isEmpty);

    await _switchTo('an');
    expect(SettingsService.monthlyBudget, 5000000);
    expect(SettingsService.healthProfile?.heightCm, 170);
    expect(HabitRepository.habits.value.single.name, 'Uống nước');

    await SettingsService.clearHealthProfile();
    expect(SettingsService.healthProfile, isNull);
    expect(SettingsService.monthlyBudget, 5000000);
  });

  test(
    'du lieu dung chung cua ban cu chi ve tay nguoi dang dung may',
    () async {
      Future<void> seedLegacy() async {
        final settings = SecureBoxes.box<dynamic>('app_settings');
        await settings.delete('_legacy_checked:personal');
        await settings.put('monthly_budget', 777);
      }

      // Không ai đăng nhập ở lần mở đầu: không giao cho người đăng nhập sau.
      await _switchTo(null);
      await seedLegacy();
      await SettingsService.switchUser(null);
      await _switchTo('nguoi-moi');
      expect(SettingsService.monthlyBudget, 0);

      // Đang đăng nhập khi cập nhật app: dữ liệu là của người đó.
      await seedLegacy();
      await SettingsService.switchUser('nguoi-moi');
      expect(SettingsService.monthlyBudget, 777);
    },
  );

  test('thoi quen khi chua dang nhap duoc gop vao tai khoan', () async {
    await _switchTo(null);
    await HabitRepository.add('Đọc sách');
    await _switchTo('cuong');
    expect(HabitRepository.habits.value.single.name, 'Đọc sách');
    await _switchTo(null);
    expect(HabitRepository.habits.value, isEmpty);
  });

  test('dang xuat xoa ca tep dinh kem tren may', () async {
    await _switchTo('dung');
    final file = File('${dir.path}/anh.png')..writeAsStringSync('x');
    await LocalDb.createTask(title: 'Có ảnh', attachments: [file.path]);
    LocalDb.wipeOnSwitch('dung');
    await _switchTo(null);
    expect(file.existsSync(), isFalse);
    await _switchTo('dung');
    expect(LocalDb.getAllTasks(), isEmpty);
  });

  test('doi may: khoi phuc ca ngan sach, suc khoe va thoi quen', () async {
    await _switchTo('may-cu');
    await SettingsService.setMonthlyBudget(3000000);
    await SettingsService.saveHealthProfile(_profile);
    await HabitRepository.add('Chạy bộ');
    final habit = HabitRepository.habits.value.single;
    await HabitRepository.toggleDay(habit.id, DateTime(2026, 12, 20));
    final backup = BackupCodec.decode(BackupService.exportContent());

    await _switchTo('may-moi');
    final result = await BackupService.restore(backup);
    expect(result.restoredPersonal, hasLength(3));
    expect(SettingsService.monthlyBudget, 3000000);
    expect(SettingsService.healthProfile?.heightCm, 170);
    expect(
      HabitRepository.habits.value.single.isDoneOn(DateTime(2026, 12, 20)),
      isTrue,
    );

    // Khôi phục lại lần nữa không đè lên điều người dùng vừa đặt.
    await SettingsService.setMonthlyBudget(9000000);
    final again = await BackupService.restore(backup);
    expect(again.restoredPersonal, isEmpty);
    expect(SettingsService.monthlyBudget, 9000000);
  });

  test('mot cau nhieu thu tao moi ngay mot viec, giu gio ket thuc', () async {
    await _switchTo('tap-gym');
    final days = [
      DateTime(2030, 1, 7, 6),
      DateTime(2030, 1, 9, 6),
      DateTime(2030, 1, 11, 6),
    ];
    final ids = await ScheduleActionRunner.addTasks(
      title: 'Tập gym',
      dueDate: days.first,
      endAt: DateTime(2030, 1, 7, 7),
      dueDates: days,
      recurrence: TaskRecurrence.weekly,
    );
    expect(ids, hasLength(3));
    final tasks = LocalDb.getAllTasks()
      ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    expect(tasks.map((t) => t.dueDate), days);
    expect(tasks.last.endAt, DateTime(2030, 1, 11, 7));
    expect(
      tasks.every((t) => t.recurrenceType == TaskRecurrence.weekly.index),
      isTrue,
    );
  });

  group('ExpenseDb', () {
    setUp(() async {
      await _switchTo('chi-tieu-${DateTime.now().microsecondsSinceEpoch}');
    });

    test('them, sua, loc theo thang va xoa', () async {
      final changed = <String>[];
      final deleted = <(String, DateTime)>[];
      ExpenseDb.onChanged = (e) => changed.add(e.id);
      ExpenseDb.onDeleted = (id, at) => deleted.add((id, at));

      final coffee = await ExpenseDb.add(
        amount: 35000,
        isIncome: false,
        categoryId: 'food',
        date: DateTime(2026, 12, 20),
        note: ' Cà phê ',
      );
      await ExpenseDb.add(
        amount: 100,
        isIncome: false,
        categoryId: 'food',
        date: DateTime(2026, 11, 20),
      );
      expect(coffee.note, 'Cà phê');
      expect(ExpenseDb.inMonth(DateTime(2026, 12)).single.id, coffee.id);

      final before = coffee.updatedAt!;
      coffee.amount = 40000;
      await ExpenseDb.update(coffee);
      expect(ExpenseDb.get(coffee.id)!.amount, 40000);
      expect(coffee.updatedAt!.isAfter(before), isTrue);

      final removed = coffee.copy();
      await ExpenseDb.delete(coffee.id);
      expect(ExpenseDb.get(coffee.id), isNull);
      expect(deleted.single.$1, coffee.id);
      expect(deleted.single.$2.isAfter(removed.updatedAt!), isTrue);

      // Hoàn tác phải mới hơn lệnh xóa thì máy chủ mới nhận.
      await ExpenseDb.restore(removed);
      expect(removed.updatedAt!.isAfter(deleted.single.$2), isTrue);
      expect(changed, contains(coffee.id));
    });

    test('ban tu may khac khong bi gui nguoc len', () async {
      var pushes = 0;
      ExpenseDb.onChanged = (_) => pushes++;
      ExpenseDb.onDeleted = (_, _) => pushes++;
      final now = DateTime.now();
      await ExpenseDb.putFromRemote(
        ExpenseModel(
          id: 'r1',
          amount: 1,
          categoryId: 'food',
          date: now,
          createdAt: now,
        ),
      );
      expect(ExpenseDb.get('r1'), isNotNull);
      await ExpenseDb.deleteFromRemote('r1');
      expect(ExpenseDb.get('r1'), isNull);
      expect(pushes, 0);
    });

    test('khoan ghi khi chua dang nhap duoc gop vao tai khoan', () async {
      await _switchTo(null);
      final guest = await ExpenseDb.add(
        amount: 1000,
        isIncome: false,
        categoryId: 'food',
        date: DateTime(2026, 12, 1),
      );
      await _switchTo('gop');
      expect(ExpenseDb.get(guest.id)?.amount, 1000);
    });
  });

  group('BackupService', () {
    setUp(() async {
      await _switchTo('sao-luu-${DateTime.now().microsecondsSinceEpoch}');
    });

    test('khoi phuc viec da xoa thi moi hon lenh xoa', () async {
      final task = await LocalDb.createTask(title: 'Nộp báo cáo');
      final expense = await ExpenseDb.add(
        amount: 5000,
        isIncome: false,
        categoryId: 'food',
        date: DateTime(2026, 12, 1),
      );
      final backup = BackupCodec.decode(BackupService.exportContent());

      late DateTime taskDeleted;
      late DateTime expenseDeleted;
      LocalDb.onTaskDeleted = (_, _, at) => taskDeleted = at;
      ExpenseDb.onDeleted = (_, at) => expenseDeleted = at;
      await LocalDb.deleteTask(task.id);
      await ExpenseDb.delete(expense.id);

      final pushed = <TaskModel>[];
      LocalDb.onTaskChanged = pushed.add;
      final result = await BackupService.restore(backup);

      expect(result.tasksRestored, 1);
      expect(result.expensesRestored, 1);
      expect(pushed.single.updatedAt!.isAfter(taskDeleted), isTrue);
      expect(
        ExpenseDb.get(expense.id)!.updatedAt!.isAfter(expenseDeleted),
        isTrue,
      );
    });

    test('ban sao luu cu khong ghi de ban dang co', () async {
      final task = await LocalDb.createTask(title: 'Tên cũ');
      final backup = BackupCodec.decode(BackupService.exportContent());
      await LocalDb.updateTask(id: task.id, title: 'Tên mới');

      final result = await BackupService.restore(backup);
      expect(result.tasksKept, 1);
      expect(result.tasksRestored, 0);
      expect(LocalDb.getTask(task.id)!.title, 'Tên mới');
    });
  });

  group('LocalDb', () {
    setUp(() async {
      await _switchTo('viec-${DateTime.now().microsecondsSinceEpoch}');
    });

    test('doi gio bat dau thi gio ket thuc doi theo', () async {
      final task = await LocalDb.createTask(
        title: 'Họp',
        dueDate: DateTime(2027, 1, 5, 9),
        endAt: DateTime(2027, 1, 5, 11),
      );
      await LocalDb.updateTask(id: task.id, dueDate: DateTime(2027, 1, 8, 14));
      expect(LocalDb.getTask(task.id)!.endAt, DateTime(2027, 1, 8, 16));
      await LocalDb.updateTask(id: task.id, dueDate: DateTime(2027, 1, 3, 9));
      expect(LocalDb.getTask(task.id)!.endAt, DateTime(2027, 1, 3, 11));
    });

    test('viec lap giu gio ket thuc va co ma giong nhau o moi may', () async {
      final start = DateTime.now().add(const Duration(days: 1));
      final task = await LocalDb.createTask(
        title: 'Tập',
        dueDate: start,
        endAt: start.add(const Duration(hours: 2)),
        recurrenceType: 1,
      );
      await LocalDb.toggleCompleted(task.id);
      final next = LocalDb.getTask(LocalDb.getTask(task.id)!.nextTaskId!)!;
      expect(next.endAt!.difference(next.dueDate!), const Duration(hours: 2));
      expect(next.id, LocalDb.nextOccurrenceId(task.id, next.dueDate!));
      // Lần sau nữa không nối dài mã mãi.
      expect(LocalDb.nextOccurrenceId(next.id, next.dueDate!), next.id);
    });

    test('tep cho tai len khong mat khi nhan ban tu may khac', () async {
      final file = File('${dir.path}/cho.png')..writeAsStringSync('x');
      final task = await LocalDb.createTask(
        title: 'A',
        attachments: [file.path],
      );
      await LocalDb.putFromRemote(
        task.copy()..attachmentMetadataAvailable = false,
      );
      expect(LocalDb.getTask(task.id)!.attachments, [file.path]);

      final updated = await LocalDb.attachUploadedFiles(task.id, {
        file.path: 'users/u/tasks/a/cho.png',
      });
      expect(updated!.attachmentStoragePaths, ['users/u/tasks/a/cho.png']);

      // Hoàn tác xóa: tệp còn trên máy phải được tải lại.
      final copy = updated.copy();
      await LocalDb.deleteTask(task.id);
      await LocalDb.restoreTask(copy);
      expect(LocalDb.getTask(task.id)!.attachmentStoragePaths, ['']);
    });
  });

  test('SyncClock luon tang va khong ket o tuong lai', () {
    final now = DateTime(2026, 12, 24, 9);
    final ahead = now.add(const Duration(minutes: 10));
    expect(SyncClock.next('x', ahead, now: now).isAfter(ahead), isTrue);
    final wrong = now.add(const Duration(days: 400));
    expect(SyncClock.next('y', wrong, now: now), now);
  });
}
