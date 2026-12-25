/// Trạng thái của một phiên Pomodoro. Không dùng Timer nên dễ kiểm thử:
/// người gọi gọi [tick] định kỳ. Thời gian tính theo đồng hồ, không theo số
/// lần gọi, nên màn hình tắt hay app bị tạm dừng cũng không làm đếm chậm.
enum FocusPhase { work, rest }

class FocusSession {
  FocusSession({
    required this.workMinutes,
    required this.restMinutes,
    DateTime Function()? clock,
  }) : assert(workMinutes > 0 && restMinutes > 0),
       _clock = clock ?? DateTime.now,
       _remainingSeconds = workMinutes * 60;

  final int workMinutes;
  final int restMinutes;
  final DateTime Function() _clock;

  /// Lúc pha hiện tại kết thúc khi đang chạy.
  DateTime? _phaseEndsAt;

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

  void start() {
    if (_running) return;
    _running = true;
    _phaseEndsAt = _clock().add(Duration(seconds: _remainingSeconds));
  }

  void pause() {
    if (!_running) return;
    _remainingSeconds = _secondsLeft().clamp(1, phaseTotalSeconds);
    _running = false;
    _phaseEndsAt = null;
  }

  /// Quay về đầu phiên làm việc và dừng đếm.
  void reset() {
    _running = false;
    _phaseEndsAt = null;
    _phase = FocusPhase.work;
    _remainingSeconds = workMinutes * 60;
    _completedWorkPhases = 0;
  }

  /// Chuyển sang pha kế tiếp ngay, giữ nguyên trạng thái đang chạy/dừng.
  void skip() => _advance(_clock());

  int _secondsLeft() =>
      (_phaseEndsAt!.difference(_clock()).inMilliseconds / 1000).ceil();

  /// Cập nhật theo đồng hồ. Trả về `true` nếu vừa chuyển pha. Nếu app bị dừng
  /// lâu hơn cả một pha thì đi tiếp qua từng pha đã trôi qua.
  bool tick() {
    if (!_running) return false;
    var switched = false;
    while (_secondsLeft() <= 0) {
      _advance(_phaseEndsAt!);
      switched = true;
    }
    _remainingSeconds = _secondsLeft();
    return switched;
  }

  /// Các lần chuyển pha sắp tới khi đang chạy: pha nào kết thúc và lúc nào.
  List<({FocusPhase phase, DateTime at})> upcomingEnds(int count) {
    final result = <({FocusPhase phase, DateTime at})>[];
    var at = _phaseEndsAt;
    var phase = _phase;
    while (at != null && result.length < count) {
      result.add((phase: phase, at: at));
      phase = phase == FocusPhase.work ? FocusPhase.rest : FocusPhase.work;
      at = at.add(
        Duration(minutes: phase == FocusPhase.work ? workMinutes : restMinutes),
      );
    }
    return result;
  }

  void _advance(DateTime startedAt) {
    if (_phase == FocusPhase.work) {
      _completedWorkPhases++;
      _phase = FocusPhase.rest;
    } else {
      _phase = FocusPhase.work;
    }
    _remainingSeconds = phaseTotalSeconds;
    if (_running) {
      _phaseEndsAt = startedAt.add(Duration(seconds: _remainingSeconds));
    }
  }
}
