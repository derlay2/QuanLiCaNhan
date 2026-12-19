import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/app_log.dart';
import 'focus_session.dart';
import 'notification_service.dart';
import 'settings_service.dart';

/// Điều khiển bộ đếm Pomodoro dùng chung cho toàn app. Là singleton để
/// phiên tập trung không mất khi người dùng chuyển màn hình.
///
/// Khi đang ở pha làm việc và bật [SettingsService.focusBlockNotifications],
/// app bật "Không làm phiền" của hệ thống (chỉ cho thông báo ưu tiên). Khi
/// nghỉ, dừng hoặc đặt lại thì tắt lại.
class FocusTimerController extends ChangeNotifier {
  FocusTimerController._();

  static final FocusTimerController instance = FocusTimerController._();

  static const _channel = MethodChannel(
    'com.example.quan_ly_ca_nhan/focus_mode',
  );

  FocusSession? _session;
  Timer? _ticker;

  FocusSession get session => _session ??= _newSession();

  bool get running => session.running;

  static FocusSession _newSession() => FocusSession(
    workMinutes: SettingsService.focusWorkMinutes,
    restMinutes: SettingsService.focusRestMinutes,
  );

  void start() {
    session.start();
    _ticker ??= Timer.periodic(const Duration(seconds: 1), _onTick);
    unawaited(_syncDnd());
    notifyListeners();
  }

  void pause() {
    session.pause();
    _stopTicker();
    unawaited(_syncDnd());
    notifyListeners();
  }

  void reset() {
    session.reset();
    _stopTicker();
    unawaited(_syncDnd());
    notifyListeners();
  }

  void skip() {
    session.skip();
    unawaited(_syncDnd());
    notifyListeners();
  }

  /// Áp dụng thời lượng mới. Đặt lại phiên vì số phút đã đổi.
  void applyDurations() {
    _stopTicker();
    _session = _newSession();
    unawaited(_syncDnd());
    notifyListeners();
  }

  /// Khi app mở lại, phiên trong bộ nhớ đã mất. Nếu lần trước app đã bật
  /// "Không làm phiền" mà chưa tắt (do bị đóng giữa chừng) thì tắt ngay.
  Future<void> restoreDndIfStale() async {
    if (!SettingsService.focusDndActive || running) return;
    await _setDnd(false);
    await SettingsService.setFocusDndActive(false);
  }

  /// Quyền "Không làm phiền" có được cấp chưa (chỉ Android).
  Future<bool> hasDndAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasPolicyAccess') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openDndAccessSettings() async {
    try {
      await _channel.invokeMethod<void>('openPolicyAccessSettings');
    } on PlatformException {
      // Không mở được màn hình cài đặt thì bỏ qua.
    } on MissingPluginException {
      // Không phải Android.
    }
  }

  void _onTick(Timer timer) {
    final switched = session.tick();
    if (switched) {
      // Vừa chuyển pha: báo người dùng và cập nhật "Không làm phiền".
      final workEnded = session.phase == FocusPhase.rest;
      unawaited(
        NotificationService.showFocusPhaseEnded(
          workEnded: workEnded,
          restMinutes: SettingsService.focusRestMinutes,
        ),
      );
      unawaited(_syncDnd());
    }
    notifyListeners();
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _syncDnd() async {
    final shouldBlock =
        session.running &&
        session.phase == FocusPhase.work &&
        SettingsService.focusBlockNotifications;

    if (shouldBlock) {
      final ok = await _setDnd(true);
      await SettingsService.setFocusDndActive(ok);
      return;
    }
    if (SettingsService.focusDndActive) {
      await _setDnd(false);
      await SettingsService.setFocusDndActive(false);
    }
  }

  Future<bool> _setDnd(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>('setDoNotDisturb', {
            'enabled': enabled,
          }) ??
          false;
    } on PlatformException catch (e, stack) {
      AppLog.error('focus_dnd', e, stack);
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
