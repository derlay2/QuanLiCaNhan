import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/utils/task_options.dart';

void main() {
  test('khong lap thi khong co lan tiep theo', () {
    expect(nextOccurrence(DateTime(2026, 1, 1), TaskRecurrence.none), isNull);
    expect(nextOccurrence(null, TaskRecurrence.daily), isNull);
  });

  test('lap hang ngay va hang tuan giu nguyen gio', () {
    final due = DateTime(2026, 1, 31, 8, 30);
    expect(
      nextOccurrence(due, TaskRecurrence.daily),
      DateTime(2026, 2, 1, 8, 30),
    );
    expect(
      nextOccurrence(due, TaskRecurrence.weekly),
      DateTime(2026, 2, 7, 8, 30),
    );
  });

  test('lap hang thang khong tran sang thang sau', () {
    expect(
      nextOccurrence(DateTime(2026, 1, 31, 9), TaskRecurrence.monthly),
      DateTime(2026, 2, 28, 9),
    );
    expect(
      nextOccurrence(DateTime(2028, 1, 31), TaskRecurrence.monthly),
      DateTime(2028, 2, 29),
    );
    expect(
      nextOccurrence(DateTime(2026, 12, 15), TaskRecurrence.monthly),
      DateTime(2027, 1, 15),
    );
  });

  test('bo qua cac lan lap da troi qua', () {
    final due = DateTime(2026, 1, 1, 7);
    expect(
      nextOccurrence(
        due,
        TaskRecurrence.daily,
        after: DateTime(2026, 1, 5, 12),
      ),
      DateTime(2026, 1, 6, 7),
    );
    expect(
      nextOccurrence(
        DateTime(2026, 1, 31),
        TaskRecurrence.monthly,
        after: DateTime(2026, 3, 1),
      ),
      DateTime(2026, 3, 31),
    );
  });
}
