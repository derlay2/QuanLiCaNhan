import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$');

bool isValidEmail(String value) => _emailPattern.hasMatch(value.trim());

/// Câu báo lỗi khi đăng nhập Google, `null` nếu người dùng tự đóng cửa sổ chọn
/// tài khoản.
///
/// Android trả cùng mã `canceled` cho cả việc tự hủy lẫn "[16] Account reauth
/// failed", tức Google từ chối ứng dụng (thường vì chữ ký của bản cài chưa được
/// khai báo trên Firebase). Phải nhìn mô tả mới phân biệt được.
String? googleSignInErrorMessage(GoogleSignInException error) {
  final description = (error.description ?? '').toLowerCase();
  switch (error.code) {
    case GoogleSignInExceptionCode.canceled:
      return description.contains('reauth')
          ? 'Google chưa xác nhận được ứng dụng này. Hãy thử lại sau, hoặc '
                'đăng nhập bằng email.'
          : null;
    case GoogleSignInExceptionCode.interrupted:
      return 'Đăng nhập Google bị gián đoạn, hãy thử lại';
    case GoogleSignInExceptionCode.clientConfigurationError:
    case GoogleSignInExceptionCode.providerConfigurationError:
      return 'Đăng nhập Google chưa dùng được trên bản cài này. Hãy đăng nhập '
          'bằng email.';
    default:
      return description.contains('no credential')
          ? 'Máy chưa có tài khoản Google. Hãy thêm tài khoản trong Cài đặt '
                'của máy rồi thử lại.'
          : 'Đăng nhập Google thất bại, hãy thử lại';
  }
}

String firebaseAuthErrorMessage(FirebaseAuthException error) {
  return switch (error.code) {
    'email-already-in-use' => 'Email này đã được đăng ký',
    'invalid-credential' ||
    'invalid-login-credentials' ||
    'INVALID_LOGIN_CREDENTIALS' ||
    'wrong-password' ||
    'user-not-found' => 'Email hoặc mật khẩu không đúng',
    'weak-password' => 'Mật khẩu cần có ít nhất 6 ký tự',
    'invalid-email' => 'Email không hợp lệ',
    'user-disabled' => 'Tài khoản này đã bị khóa',
    'account-exists-with-different-credential' =>
      'Email này đã đăng ký bằng cách khác. Hãy đăng nhập bằng cách bạn đã '
          'dùng lần đầu.',
    'network-request-failed' => 'Không có kết nối mạng',
    'too-many-requests' => 'Thử lại sau vì có quá nhiều yêu cầu',
    'operation-not-allowed' =>
      'Phương thức đăng nhập này chưa được bật. Bạn vẫn có thể dùng ứng '
          'dụng không cần tài khoản.',
    _ => 'Không thực hiện được, hãy thử lại (mã: ${error.code})',
  };
}
