import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/widgets/home/week_calendar.dart';

TaskModel _task(String id, String title, DateTime due, {int priority = 1}) =>
    TaskModel(
      id: id,
      title: title,
      createdAt: DateTime(2026, 1, 1),
      dueDate: due,
      priorityLevel: priority,
    );

Widget _host(WeekCalendar calendar) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: calendar)),
);

void main() {
  test('mondayOf tra ve thu Hai cua tuan chua ngay do', () {
    // 2026-03-29 la Chu nhat, tuan bat dau 2026-03-23.
    expect(
      WeekCalendar.mondayOf(DateTime(2026, 3, 29, 15)),
      DateTime(2026, 3, 23),
    );
    expect(WeekCalendar.mondayOf(DateTime(2026, 3, 30)), DateTime(2026, 3, 30));
  });

  test('hourAt doi vi tri thanh gio 0-23 va khop voi yOfHour', () {
    expect(WeekCalendar.hourAt(0), 0);
    expect(WeekCalendar.hourAt(100000), 23);
    for (var hour = 0; hour < WeekCalendar.hoursInDay; hour++) {
      // Đầu mỗi giờ phải ra đúng giờ đó, không bị lệch sang giờ trước.
      expect(WeekCalendar.hourAt(WeekCalendar.yOfHour(hour) + 1), hour);
    }
  });

  test('rangeLabel hien khoang tu thu Hai den Chu nhat', () {
    expect(WeekCalendar.rangeLabel(DateTime(2026, 3, 30)), '30/3 – 5/4/2026');
  });

  testWidgets('hien 7 cot ngay, dung hang gio cua viec va nhan 0h-23h', (
    tester,
  ) async {
    final monday = DateTime(2026, 3, 30);
    final tasks = [
      _task('1', 'Gọi điện chăm', DateTime(2026, 3, 30, 9), priority: 2),
      _task('2', 'Họp nhóm', DateTime(2026, 4, 1, 14, 30)),
    ];

    await tester.pumpWidget(
      _host(
        WeekCalendar(
          weekStart: monday,
          selectedDate: monday,
          tasks: tasks,
          onPreviousWeek: () {},
          onNextWeek: () {},
          onDateSelected: (_) {},
        ),
      ),
    );

    for (final label in WeekCalendar.weekdayLabels) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('30/3'), findsOneWidget);
    expect(find.text('0h'), findsOneWidget);
    expect(find.text('23h'), findsOneWidget);
    expect(find.textContaining('Gọi điện chăm'), findsOneWidget);
    expect(find.textContaining('Họp nhóm'), findsOneWidget);
  });

  testWidgets('kéo việc vào một ô thì báo đúng ngày và giờ trong 0-23', (
    tester,
  ) async {
    final monday = DateTime(2026, 3, 30);
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final task = _task('d', 'Nộp báo cáo', DateTime(2026, 3, 30, 17));
    final dropped = <(TaskModel, DateTime, int)>[];
    final hovers = <DateTime?>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              LongPressDraggable<TaskModel>(
                data: task,
                feedback: const SizedBox(width: 60, height: 30),
                child: const SizedBox(
                  key: ValueKey('source'),
                  width: 80,
                  height: 40,
                  child: Text('kéo'),
                ),
              ),
              SizedBox(
                height: 760,
                child: WeekCalendar(
                  weekStart: monday,
                  selectedDate: monday,
                  tasks: const [],
                  onPreviousWeek: () {},
                  onNextWeek: () {},
                  onDateSelected: (_) {},
                  onTaskDropped: (t, day, hour) => dropped.add((t, day, hour)),
                  onTaskHover: hovers.add,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final source = tester.getCenter(find.byKey(const ValueKey('source')));
    final target = tester.getCenter(find.text('T6')) + const Offset(0, 200);

    final gesture = await tester.startGesture(source);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(dropped, hasLength(1));
    final (droppedTask, day, hour) = dropped.single;
    expect(droppedTask.title, 'Nộp báo cáo');
    expect(day, DateTime(2026, 4, 3));
    expect(hour, inInclusiveRange(0, 23));
    // Khi đang kéo phải có ít nhất một lần báo khung giờ, và cuối cùng xóa đi.
    expect(hovers.whereType<DateTime>(), isNotEmpty);
    expect(hovers.last, isNull);
  });

  testWidgets('kéo thẻ việc xuống 2 giờ thì đổi giờ của chính việc đó', (
    tester,
  ) async {
    final monday = DateTime(2026, 3, 30);
    final task = _task('e', 'Họp nhóm', DateTime(2026, 4, 1, 10));
    final changes = <(TaskModel, DateTime)>[];

    await tester.pumpWidget(
      _host(
        WeekCalendar(
          weekStart: monday,
          selectedDate: monday,
          tasks: [task],
          onPreviousWeek: () {},
          onNextWeek: () {},
          onDateSelected: (_) {},
          onTaskTimeChanged: (t, due) => changes.add((t, due)),
        ),
      ),
    );

    // Hai giờ tương đương 2 × rowHeight dp kéo xuống.
    final dy = 2 * WeekCalendar.rowHeight;
    await tester.drag(find.textContaining('Họp nhóm'), Offset(0, dy));
    await tester.pumpAndSettle();

    expect(changes, hasLength(1));
    expect(changes.single.$1.title, 'Họp nhóm');
    expect(changes.single.$2, DateTime(2026, 4, 1, 12));
  });

  testWidgets('rê thẻ vào mũi tên tuần sau rồi giữ thì chuyển tuần một lần', (
    tester,
  ) async {
    final monday = DateTime(2026, 3, 30);
    final task = _task('n', 'Nộp báo cáo', DateTime(2026, 3, 30, 17));
    var nextCalls = 0;

    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              LongPressDraggable<TaskModel>(
                data: task,
                feedback: const SizedBox(width: 60, height: 30),
                child: const SizedBox(
                  key: ValueKey('src'),
                  width: 80,
                  height: 40,
                  child: Text('kéo'),
                ),
              ),
              SizedBox(
                height: 760,
                child: WeekCalendar(
                  weekStart: monday,
                  selectedDate: monday,
                  tasks: const [],
                  onPreviousWeek: () {},
                  onNextWeek: () => nextCalls++,
                  onDateSelected: (_) {},
                  onTaskDropped: (_, _, _) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final source = tester.getCenter(find.byKey(const ValueKey('src')));
    final arrow = tester.getCenter(find.byIcon(Icons.chevron_right_rounded));

    final gesture = await tester.startGesture(source);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(arrow);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(nextCalls, 1);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(nextCalls, 1);
  });

  testWidgets('kéo thẻ trên lưới sang ngày khác thì chuyển chính việc đó', (
    tester,
  ) async {
    final monday = DateTime(2026, 3, 30);
    final task = _task('m', 'Họp nhóm', DateTime(2026, 3, 30, 10, 30));
    final moves = <(TaskModel, DateTime, int)>[];

    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        WeekCalendar(
          weekStart: monday,
          selectedDate: monday,
          tasks: [task],
          onPreviousWeek: () {},
          onNextWeek: () {},
          onDateSelected: (_) {},
          onTaskDropped: (_, _, _) {},
          onTaskMoved: (t, day, hour) => moves.add((t, day, hour)),
        ),
      ),
    );

    final chip = tester.getCenter(find.textContaining('Họp nhóm'));
    final target = tester.getCenter(find.text('T5')) + const Offset(0, 200);

    final gesture = await tester.startGesture(chip);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(moves, hasLength(1));
    final (moved, day, hour) = moves.single;
    expect(moved.id, 'm');
    expect(day, DateTime(2026, 4, 2));
    expect(hour, inInclusiveRange(0, 23));
  });

  for (final (name, zone, hold, expected) in [
    ('thả ngay vào vùng Xóa thì yêu cầu xóa một lần', 'Xóa', 0, 1),
    ('giữ hơn 1 giây trong vùng Xóa rồi thả thì xóa một lần', 'Xóa', 1200, 1),
    ('thả ngay vào vùng Dời thì không xóa', 'Dời', 0, 0),
  ]) {
    testWidgets(name, (tester) async {
      final monday = DateTime(2026, 3, 30);
      final deleted = <String>[];
      final moves = <String>[];

      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _host(
          WeekCalendar(
            weekStart: monday,
            selectedDate: monday,
            tasks: [_task('x', 'Họp nhóm', DateTime(2026, 3, 30, 10))],
            onPreviousWeek: () {},
            onNextWeek: () {},
            onDateSelected: (_) {},
            onTaskDropped: (_, _, _) {},
            onTaskMoved: (t, _, _) => moves.add(t.id),
            onTaskDeleteRequested: (t) => deleted.add(t.id),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.textContaining('Họp nhóm')),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveTo(tester.getCenter(find.text(zone)));
      await tester.pump(Duration(milliseconds: hold));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(deleted, hasLength(expected));
      expect(moves, isEmpty);
      expect(find.text('Xóa'), findsNothing);
    });
  }

  testWidgets('chạm tiêu đề cột gọi onDateSelected với đúng ngày', (
    tester,
  ) async {
    final monday = DateTime(2026, 3, 30);
    DateTime? picked;

    await tester.pumpWidget(
      _host(
        WeekCalendar(
          weekStart: monday,
          selectedDate: monday,
          tasks: const [],
          onPreviousWeek: () {},
          onNextWeek: () {},
          onDateSelected: (day) => picked = day,
        ),
      ),
    );

    await tester.tap(find.text('T5'));
    await tester.pump();
    expect(picked, DateTime(2026, 4, 2));
  });
}
