import 'package:local_auth/local_auth.dart';

/// Xác thực bằng vân tay hoặc mã khóa màn hình của máy. Không lưu mật khẩu riêng.
class AppLockService {
  AppLockService._();

  static final LocalAuthentication _auth = LocalAuthentication();

  /// `true` khi máy có vân tay hoặc mã khóa màn hình để xác thực.
  static Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Hiện hộp thoại xác thực. Trả về `false` nếu hủy, sai hoặc lỗi.
  static Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }
}
