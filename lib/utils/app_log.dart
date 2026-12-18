import 'dart:developer' as developer;

/// Ghi log lỗi có ngữ cảnh. Dùng thay cho `catch (_) {}` để lỗi vẫn truy vết được
/// khi người dùng chỉ thấy thông báo chung.
class AppLog {
  const AppLog._();

  static const _name = 'quan_ly_ca_nhan';

  static void error(String scope, Object error, [StackTrace? stackTrace]) {
    developer.log(
      '$scope: $error',
      name: _name,
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
