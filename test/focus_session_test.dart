import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/services/focus_session.dart';

/// Đồng hồ giả: mỗi lần gọi [second] là một giây trôi qua.
var _now = DateTime(2026, 9, 6, 10);

FocusSession _session({required int workMinutes, required int restMinutes}) =>
    FocusSession(
      workMinutes: workMinutes,
      restMinutes: restMinutes,
      clock: () => _now,
    );

extension on FocusSession {
  bool second() {
    _now = _now.add(const Duration(seconds: 1));
    return tick();
  }
}

void main() {
  group('FocusSession', () {
    test('bắt đầu ở pha làm việc đủ 25 phút và chưa đếm khi chưa start', () {
      final session = _session(workMinutes: 25, restMinutes: 5);
      expect(session.phase, FocusPhase.work);
      expect(session.remainingSeconds, 25 * 60);
      expect(session.running, isFalse);

      expect(session.second(), isFalse);
      expect(session.remainingSeconds, 25 * 60);
    });

    test('đếm giảm khi đang chạy và chuyển sang nghỉ khi hết giờ', () {
      final session = _session(workMinutes: 1, restMinutes: 2)..start();

      for (var i = 0; i < 59; i++) {
        expect(session.second(), isFalse);
      }
      expect(session.remainingSeconds, 1);

      expect(session.second(), isTrue);
      expect(session.phase, FocusPhase.rest);
      expect(session.remainingSeconds, 2 * 60);
      expect(session.completedWorkPhases, 1);
      // Tự tiếp tục đếm ở pha nghỉ.
      expect(session.running, isTrue);
    });

    test('hết pha nghỉ quay lại pha làm việc', () {
      final session = _session(workMinutes: 1, restMinutes: 1)..start();
      session.skip(); // làm việc -> nghỉ
      expect(session.phase, FocusPhase.rest);

      for (var i = 0; i < 59; i++) {
        session.second();
      }
      expect(session.second(), isTrue);
      expect(session.phase, FocusPhase.work);
      expect(session.remainingSeconds, 60);
      expect(session.completedWorkPhases, 1);
    });

    test('pause dừng đếm, reset đưa về đầu và xóa số phiên', () {
      final session = _session(workMinutes: 1, restMinutes: 1)..start();
      session.second();
      session.pause();
      final frozen = session.remainingSeconds;
      expect(session.second(), isFalse);
      expect(session.remainingSeconds, frozen);

      session.skip();
      session.reset();
      expect(session.phase, FocusPhase.work);
      expect(session.remainingSeconds, 60);
      expect(session.running, isFalse);
      expect(session.completedWorkPhases, 0);
    });

    test('phaseTotalSeconds theo đúng pha hiện tại', () {
      final session = _session(workMinutes: 25, restMinutes: 5);
      expect(session.phaseTotalSeconds, 25 * 60);
      session.skip();
      expect(session.phaseTotalSeconds, 5 * 60);
    });
  });

  test('biết trước các lần hết giờ để hẹn với hệ thống', () {
    final session = _session(workMinutes: 25, restMinutes: 5);
    expect(session.upcomingEnds(2), isEmpty);
    session.start();
    final start = _now;
    expect(session.upcomingEnds(3), [
      (phase: FocusPhase.work, at: start.add(const Duration(minutes: 25))),
      (phase: FocusPhase.rest, at: start.add(const Duration(minutes: 30))),
      (phase: FocusPhase.work, at: start.add(const Duration(minutes: 55))),
    ]);
    session.pause();
    expect(session.upcomingEnds(2), isEmpty);
  });
}
