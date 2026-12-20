import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/day_planner.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(
  String title, {
  DateTime? due,
  DateTime? end,
  bool done = false,
  DateTime? completedAt,
  int priority = 1,
}) => TaskModel(
  id: title,
  title: title,
  createdAt: DateTime(2026, 9, 1),
  dueDate: due,
  endAt: end,
  isCompleted: done,
  completedAt: completedAt,
  priorityLevel: priority,
);

void main() {
  // Thu Sau 18/09/2026, 08:00.
  final morningNow = DateTime(2026, 9, 18, 8);

  group('ke hoach dau ngay', () {
    test('viec ton tu hom qua duoc dua len dau va co the chuyen sang', () {
      final plan = DayPlanner.morning([
        _task('Hom qua', due: DateTime(2026, 9, 17, 9)),
        _task('Hom nay', due: DateTime(2026, 9, 18, 10)),
      ], morningNow);

      expect(plan.carryOver.map((t) => t.title), ['Hom qua']);
      expect(plan.chosen.first.title, 'Hom qua');
      expect(plan.deferred, isEmpty);
    });

    test('vuot suc chua thi phan con lai de sang ngay sau va bao qua tai', () {
      final plan = DayPlanner.morning(
        [
          _task(
            'A',
            due: DateTime(2026, 9, 18, 9),
            end: DateTime(2026, 9, 18, 12),
          ),
          _task(
            'B',
            due: DateTime(2026, 9, 18, 13),
            end: DateTime(2026, 9, 18, 16),
          ),
        ],
        morningNow,
        capacityMinutes: 240,
      );

      expect(plan.overloaded, isTrue);
      expect(plan.chosen.map((t) => t.title), ['A']);
      expect(plan.deferred.map((t) => t.title), ['B']);
      expect(plan.plannedMinutes, 180 + 180);
    });

    test('viec ngay mai va viec khong co han khong vao ke hoach hom nay', () {
      final plan = DayPlanner.morning([
        _task('Ngay mai', due: DateTime(2026, 9, 19, 9)),
        _task('Khong han'),
      ], morningNow);

      expect(plan.chosen, isEmpty);
      expect(plan.carryOver, isEmpty);
      expect(plan.overloaded, isFalse);
    });
  });

  group('tong ket buoi toi', () {
    test('dem viec xong va viec con lai trong hom nay', () {
      final evening = DayPlanner.evening([
        _task(
          'Xong',
          due: DateTime(2026, 9, 18, 9),
          done: true,
          completedAt: DateTime(2026, 9, 18, 11),
        ),
        _task('Con', due: DateTime(2026, 9, 18, 15)),
      ], DateTime(2026, 9, 18, 21));

      expect(evening.doneToday, 1);
      expect(evening.leftToday, 1);
      expect(evening.message, contains('không cần áy náy'));
    });

    test('khi xong het thi loi nhan la nghi ngoi', () {
      final evening = DayPlanner.evening([
        _task(
          'Xong',
          due: DateTime(2026, 9, 18, 9),
          done: true,
          completedAt: DateTime(2026, 9, 18, 11),
        ),
      ], DateTime(2026, 9, 18, 21));

      expect(evening.leftToday, 0);
      expect(evening.message, contains('Nghỉ ngơi'));
    });

    test('khoa khep ngay theo tung ngay', () {
      expect(
        DayPlanner.closedKey(DateTime(2026, 9, 18, 21)),
        'day_closed_2026-09-18',
      );
    });
  });

  group('loc viec theo thoi gian ranh', () {
    test(
      'viec co khoang thoi gian ngan hon hoac bang quy dinh thi duoc lay',
      () {
        final quick = DayPlanner.quickTasks([
          _task(
            'Gui email',
            due: DateTime(2026, 9, 18, 9),
            end: DateTime(2026, 9, 18, 9, 10),
          ),
          _task(
            'Viet bao cao',
            due: DateTime(2026, 9, 18, 10),
            end: DateTime(2026, 9, 18, 12),
          ),
        ], minutes: 15);

        expect(quick.map((t) => t.title), ['Gui email']);
      },
    );

    test('viec khong co khoang thi chi lay khi uu tien thap', () {
      final quick = DayPlanner.quickTasks([
        _task('Uu tien thap', priority: 0),
        _task('Uu tien vua', priority: 1),
      ], minutes: 15);

      expect(quick.map((t) => t.title), ['Uu tien thap']);
    });

    test('viec da xong khong bao gio duoc goi y', () {
      final quick = DayPlanner.quickTasks([
        _task('Da xong', priority: 0, done: true),
      ], minutes: 15);

      expect(quick, isEmpty);
    });
  });

  group('goi y nghi', () {
    test('lich kin tu 8h den 12h: co nghi trua va nghi giua ca dai', () {
      final tasks = [
        for (var h = 8; h < 12; h++)
          _task(
            'Hop $h',
            due: DateTime(2026, 9, 18, h),
            end: DateTime(2026, 9, 18, h + 1),
          ),
      ];
      final suggestions = DayPlanner.breaks(tasks, DateTime(2026, 9, 18));

      expect(suggestions.where((s) => s.kind == BreakKind.lunch), hasLength(1));
      // 4 giờ liên tục vượt mốc 3 giờ, nên có một khoảng nghỉ ngắn.
      final rest = suggestions.where((s) => s.kind == BreakKind.rest);
      expect(rest, hasLength(1));
      expect(rest.single.start, DateTime(2026, 9, 18, 11));
    });

    test('hai viec cach nhau it hon 10 phut thi goi y dem', () {
      final tasks = [
        _task(
          'A',
          due: DateTime(2026, 9, 18, 9),
          end: DateTime(2026, 9, 18, 10),
        ),
        _task(
          'B',
          due: DateTime(2026, 9, 18, 10, 5),
          end: DateTime(2026, 9, 18, 11),
        ),
      ];
      final suggestions = DayPlanner.breaks(tasks, DateTime(2026, 9, 18));

      final buffers = suggestions.where((s) => s.kind == BreakKind.buffer);
      expect(buffers, hasLength(1));
      expect(buffers.single.start, DateTime(2026, 9, 18, 10));
    });

    test('lich trong thi khong goi y gi', () {
      expect(DayPlanner.breaks(const [], DateTime(2026, 9, 18)), isEmpty);
    });

    test('nghi trua khong duoc goi y khi viec trung 12h', () {
      final suggestions = DayPlanner.breaks([
        _task(
          'Hop qua trua',
          due: DateTime(2026, 9, 18, 11, 30),
          end: DateTime(2026, 9, 18, 12, 30),
        ),
      ], DateTime(2026, 9, 18));

      expect(suggestions.where((s) => s.kind == BreakKind.lunch), isEmpty);
    });
  });
}
