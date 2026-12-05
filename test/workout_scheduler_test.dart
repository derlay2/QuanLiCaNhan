import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/health_coach.dart';
import 'package:quan_ly_ca_nhan/ai/workout_scheduler.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(String title, {DateTime? due, bool done = false}) => TaskModel(
  id: '$title-$due',
  title: title,
  createdAt: DateTime(2026, 9, 1),
  dueDate: due,
  isCompleted: done,
);

void main() {
  // Thu Hai 07/09/2026, 06:00. Mac dinh 3 buoi/tuan: Thu Hai, Thu Tu, Thu Bay.
  final now = DateTime(2026, 9, 7, 6, 0);
  final plan = HealthCoach.createPlan(
    const HealthProfile(
      heightCm: 170,
      weightKg: 65,
      age: 30,
      gender: HealthGender.man,
    ),
  );

  List<WorkoutSession> sessions(List<TaskModel> tasks, {DateTime? at}) =>
      WorkoutScheduler.sessionsFor(
        plan: plan,
        sessionMinutes: 30,
        startHour: 18,
        startMinute: 0,
        tasks: tasks,
        now: at ?? now,
      );

  test('chi xep buoi tap vao ngay khong nghi, bo ngay nghi', () {
    final found = sessions([]);

    expect(found.map((s) => s.start), [
      DateTime(2026, 9, 7, 18),
      DateTime(2026, 9, 9, 18),
      DateTime(2026, 9, 12, 18),
    ]);
    expect(found.first.end, DateTime(2026, 9, 7, 18, 30));
    expect(found.first.activity, plan.days[0].activity);
  });

  test('viec co han chot nam trong khoang tap bi danh dau trung', () {
    final found = sessions([
      _task('Nop bao cao', due: DateTime(2026, 9, 9, 18, 15)),
    ]);

    expect(found[0].hasConflict, isFalse);
    expect(found[1].hasConflict, isTrue);
    expect(found[1].conflicts.single.title, 'Nop bao cao');
    expect(found[2].hasConflict, isFalse);
  });

  test('viec ngoai khoang tap khong bi tinh la trung', () {
    final found = sessions([
      _task('Som hon', due: DateTime(2026, 9, 9, 17, 59)),
      _task('Muon hon', due: DateTime(2026, 9, 9, 18, 31)),
    ]);

    expect(found[1].hasConflict, isFalse);
  });

  test('viec da xong khong tinh la trung', () {
    final found = sessions([
      _task('Da xong', due: DateTime(2026, 9, 9, 18, 10), done: true),
    ]);

    expect(found[1].hasConflict, isFalse);
  });

  test('buoi tap da co cong viec cung ten va gio thi danh dau da them', () {
    final found = sessions([
      _task(
        'Tập luyện: ${plan.days[0].activity}',
        due: DateTime(2026, 9, 7, 18),
      ),
    ]);

    expect(found[0].alreadyAdded, isTrue);
    expect(found[1].alreadyAdded, isFalse);
  });

  test('bo buoi tap da qua gio', () {
    final found = sessions([], at: DateTime(2026, 9, 7, 19, 0));

    expect(found.map((s) => s.start.day), [9, 12]);
  });
}
