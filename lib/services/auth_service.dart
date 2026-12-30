import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../utils/app_log.dart';

class AuthService {
  AuthService._();

  // Injected at build time from .env (see scripts/run_with_env.ps1).
  static const _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  static bool _googleReady = false;

  /// Lỗi ở đây chỉ làm hỏng đăng nhập Google, không được chặn việc mở app.
  static Future<void> initialize() async {
    try {
      await _prepareGoogle();
    } catch (error, stackTrace) {
      AppLog.error('auth_service.initialize', error, stackTrace);
    }
  }

  static Future<void> _prepareGoogle() async {
    if (_googleReady) {
      return;
    }
    await _googleSignIn.initialize(serverClientId: _serverClientId);
    _googleReady = true;
  }

  static Stream<User?> get authStateChanges => _auth.authStateChanges();

  static User? get currentUser => _auth.currentUser;

  static Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  static Future<UserCredential> registerWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  static Future<UserCredential> signInWithGoogle() async {
    await _prepareGoogle();
    final account = await _googleSignIn.authenticate();
    final googleAuthentication = account.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: googleAuthentication.idToken,
    );
    return _auth.signInWithCredential(credential);
  }

  static Future<void> sendPasswordResetEmail(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  static Future<void> signOut() async {
    await _auth.signOut();
    // Đã đăng xuất khỏi ứng dụng; bước này chỉ để lần sau được chọn lại tài
    // khoản Google, hỏng cũng không sao.
    try {
      await _googleSignIn.signOut();
    } catch (error, stackTrace) {
      AppLog.error('auth_service.signOut', error, stackTrace);
    }
  }
}

/// Các thao tác màn hình đăng nhập cần, tách ra để test thay được máy chủ.
class AuthActions {
  const AuthActions();

  Future<void> signInWithEmail(String email, String password) =>
      AuthService.signInWithEmail(email: email, password: password);

  Future<void> register(String email, String password) =>
      AuthService.registerWithEmail(email: email, password: password);

  Future<void> signInWithGoogle() => AuthService.signInWithGoogle();

  Future<void> sendPasswordReset(String email) =>
      AuthService.sendPasswordResetEmail(email);
}
