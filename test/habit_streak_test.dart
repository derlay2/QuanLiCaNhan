import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/services/habit_streak.dart';

void main() {
  final today = DateTime(2026, 12, 19);

  String key(int daysAgo) =>
      habitDayKey(today.subtract(Duration(days: daysAgo)));

  group('habitDayKey', () {
    test('định dạng yyyy-MM-dd có số 0 đứng đầu', () {
      expect(habitDayKey(DateTime(2026, 3, 5)), '2026-03-05');
    });
  });

  group('habitCurrentStreak', () {
    test('chưa có ngày nào thì bằng 0', () {
      expect(habitCurrentStreak(<String>{}, today), 0);
    });

    test('đếm liên tiếp đến hôm nay', () {
      final done = {key(0), key(1), key(2)};
      expect(habitCurrentStreak(done, today), 3);
    });

    test('hôm nay chưa làm nhưng hôm qua có thì chuỗi vẫn giữ', () {
      final done = {key(1), key(2)};
      expect(habitCurrentStreak(done, today), 2);
    });

    test('cách hơn một ngày thì chuỗi bị đứt', () {
      final done = {key(2), key(3)};
      expect(habitCurrentStreak(done, today), 0);
    });

    test('ngày bị bỏ giữa chừng cắt chuỗi', () {
      final done = {key(0), key(1), key(3), key(4)};
      expect(habitCurrentStreak(done, today), 2);
    });

    test('không phụ thuộc giờ trong ngày', () {
      final done = {key(0), key(1)};
      expect(
        habitCurrentStreak(done, DateTime(2026, 12, 19, 23, 59)),
        habitCurrentStreak(done, today),
      );
    });
  });
}
