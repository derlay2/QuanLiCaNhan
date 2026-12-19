/// Trạng thái của một phiên Pomodoro. Không dùng Timer nên dễ kiểm thử:
/// người gọi chịu trách nhiệm gọi [tick] mỗi giây.
enum FocusPhase { work, rest }

class FocusSession {
  FocusSession({required this.workMinutes, required this.restMinutes})
    : assert(workMinutes > 0 && restMinutes > 0),
      _remainingSeconds = workMinutes * 60;

  final int workMinutes;
  final int restMinutes;

  FocusPhase _phase = FocusPhase.work;
  int _remainingSeconds;
  bool _running = false;
  int _completedWorkPhases = 0;

  FocusPhase get phase => _phase;
  int get remainingSeconds => _remainingSeconds;
  bool get running => _running;

  /// Số phiên làm việc đã hoàn thành kể từ lần reset gần nhất.
  int get completedWorkPhases => _completedWorkPhases;

  int get phaseTotalSeconds =>
      (_phase == FocusPhase.work ? workMinutes : restMinutes) * 60;

  void start() => _running = true;

  void pause() => _running = false;

  /// Quay về đầu phiên làm việc và dừng đếm.
  void reset() {
    _running = false;
    _phase = FocusPhase.work;
    _remainingSeconds = workMinutes * 60;
    _completedWorkPhases = 0;
  }

  /// Chuyển sang pha kế tiếp ngay, giữ nguyên trạng thái đang chạy/dừng.
  void skip() => _advance();

  /// Giảm một giây khi đang chạy. Trả về `true` nếu vừa chuyển pha.
  bool tick() {
    if (!_running) return false;
    _remainingSeconds--;
    if (_remainingSeconds <= 0) {
      _advance();
      return true;
    }
    return false;
  }

  void _advance() {
    if (_phase == FocusPhase.work) {
      _completedWorkPhases++;
      _phase = FocusPhase.rest;
      _remainingSeconds = restMinutes * 60;
    } else {
      _phase = FocusPhase.work;
      _remainingSeconds = workMinutes * 60;
    }
  }
}
