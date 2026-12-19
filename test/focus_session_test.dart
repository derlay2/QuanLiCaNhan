import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/services/focus_session.dart';

void main() {
  group('FocusSession', () {
    test('bắt đầu ở pha làm việc đủ 25 phút và chưa đếm khi chưa start', () {
      final session = FocusSession(workMinutes: 25, restMinutes: 5);
      expect(session.phase, FocusPhase.work);
      expect(session.remainingSeconds, 25 * 60);
      expect(session.running, isFalse);

      expect(session.tick(), isFalse);
      expect(session.remainingSeconds, 25 * 60);
    });

    test('đếm giảm khi đang chạy và chuyển sang nghỉ khi hết giờ', () {
      final session = FocusSession(workMinutes: 1, restMinutes: 2)..start();

      for (var i = 0; i < 59; i++) {
        expect(session.tick(), isFalse);
      }
      expect(session.remainingSeconds, 1);

      expect(session.tick(), isTrue);
      expect(session.phase, FocusPhase.rest);
      expect(session.remainingSeconds, 2 * 60);
      expect(session.completedWorkPhases, 1);
      // Tự tiếp tục đếm ở pha nghỉ.
      expect(session.running, isTrue);
    });

    test('hết pha nghỉ quay lại pha làm việc', () {
      final session = FocusSession(workMinutes: 1, restMinutes: 1)..start();
      session.skip(); // làm việc -> nghỉ
      expect(session.phase, FocusPhase.rest);

      for (var i = 0; i < 59; i++) {
        session.tick();
      }
      expect(session.tick(), isTrue);
      expect(session.phase, FocusPhase.work);
      expect(session.remainingSeconds, 60);
      expect(session.completedWorkPhases, 1);
    });

    test('pause dừng đếm, reset đưa về đầu và xóa số phiên', () {
      final session = FocusSession(workMinutes: 1, restMinutes: 1)..start();
      session.tick();
      session.pause();
      final frozen = session.remainingSeconds;
      expect(session.tick(), isFalse);
      expect(session.remainingSeconds, frozen);

      session.skip();
      session.reset();
      expect(session.phase, FocusPhase.work);
      expect(session.remainingSeconds, 60);
      expect(session.running, isFalse);
      expect(session.completedWorkPhases, 0);
    });

    test('phaseTotalSeconds theo đúng pha hiện tại', () {
      final session = FocusSession(workMinutes: 25, restMinutes: 5);
      expect(session.phaseTotalSeconds, 25 * 60);
      session.skip();
      expect(session.phaseTotalSeconds, 5 * 60);
    });
  });
}
