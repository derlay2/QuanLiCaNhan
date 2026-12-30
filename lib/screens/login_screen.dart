import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../utils/app_log.dart';
import '../utils/auth_errors.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({this.actions = const AuthActions(), super.key});

  final AuthActions actions;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isRegistering = false;
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Chạy một thao tác đăng nhập: khóa các nút trong lúc chờ và báo lỗi.
  Future<void> _run(Future<void> Function() action) async {
    if (_isLoading) {
      return;
    }
    setState(() => _isLoading = true);
    String? message;
    try {
      await action();
    } on GoogleSignInException catch (error, stackTrace) {
      AppLog.error('login_screen', error, stackTrace);
      message = googleSignInErrorMessage(error);
    } on FirebaseAuthException catch (error, stackTrace) {
      AppLog.error('login_screen', error, stackTrace);
      message = firebaseAuthErrorMessage(error);
    } catch (error, stackTrace) {
      AppLog.error('login_screen', error, stackTrace);
      message = 'Không thể kết nối đến dịch vụ đăng nhập';
    }
    if (!mounted) {
      return;
    }
    setState(() => _isLoading = false);
    if (message != null) {
      _showMessage(message);
    }
  }

  Future<void> _submitEmail() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    await _run(
      () => _isRegistering
          ? widget.actions.register(email, password)
          : widget.actions.signInWithEmail(email, password),
    );
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (!isValidEmail(email)) {
      _showMessage('Hãy nhập đúng email trước khi đặt lại mật khẩu');
      return;
    }
    await _run(() async {
      await widget.actions.sendPasswordReset(email);
      // Máy chủ không cho biết email có tài khoản hay không.
      if (mounted) {
        _showMessage(
          'Nếu email này đã có tài khoản, thư đặt lại mật khẩu sẽ tới trong ít '
          'phút. Hãy xem cả mục Thư rác.',
        );
      }
    });
  }

  void _toggleMode() {
    ScaffoldMessenger.of(context).clearSnackBars();
    // reset() xóa dòng báo lỗi nhưng xóa luôn chữ đã gõ, nên phải đặt lại.
    final email = _emailController.text;
    final password = _passwordController.text;
    _formKey.currentState?.reset();
    _emailController.text = email;
    _passwordController.text = password;
    _confirmPasswordController.clear();
    setState(() => _isRegistering = !_isRegistering);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String get _title => _isRegistering ? 'Tạo tài khoản' : 'Chào mừng trở lại';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF176B87),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.checklist_rounded,
                          size: 36,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      _title,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isRegistering
                          ? 'Tạo tài khoản để sao lưu và đồng bộ công việc giữa '
                                'các thiết bị.'
                          : 'Đăng nhập để đồng bộ công việc trên mọi thiết bị. '
                                'Ứng dụng vẫn hoạt động khi không có mạng.',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      decoration: _inputDecoration(
                        label: 'Email',
                        icon: Icons.email_outlined,
                      ),
                      validator: (value) {
                        if (!isValidEmail(value ?? '')) {
                          return 'Nhập email hợp lệ';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      autofillHints: const [AutofillHints.password],
                      decoration:
                          _inputDecoration(
                            label: 'Mật khẩu',
                            icon: Icons.lock_outline_rounded,
                          ).copyWith(
                            suffixIcon: IconButton(
                              tooltip: 'Hiện hoặc ẩn mật khẩu',
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                      validator: (value) {
                        if ((value ?? '').length < 6) {
                          return 'Mật khẩu cần có ít nhất 6 ký tự';
                        }
                        return null;
                      },
                    ),
                    if (_isRegistering) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscurePassword,
                        decoration: _inputDecoration(
                          label: 'Nhập lại mật khẩu',
                          icon: Icons.lock_reset_outlined,
                        ),
                        validator: (value) {
                          if (value != _passwordController.text) {
                            return 'Mật khẩu nhập lại không khớp';
                          }
                          return null;
                        },
                      ),
                    ],
                    if (!_isRegistering)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _isLoading ? null : _resetPassword,
                          child: const Text('Quên mật khẩu?'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _isLoading ? null : _submitEmail,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF176B87),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_isRegistering ? 'Đăng ký' : 'Đăng nhập'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: Divider(color: Colors.grey.shade300)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'HOẶC',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: Colors.grey.shade300)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => _run(widget.actions.signInWithGoogle),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF172B35),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(color: Colors.grey.shade300),
                      ),
                      icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
                      label: const Text('Tiếp tục với Google'),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: _isLoading ? null : _toggleMode,
                      child: Text(
                        _isRegistering
                            ? 'Đã có tài khoản? Đăng nhập'
                            : 'Chưa có tài khoản? Đăng ký',
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => SettingsService.setGuestMode(true),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.grey.shade700,
                      ),
                      icon: const Icon(Icons.phone_android_rounded, size: 18),
                      label: const Text('Dùng không cần tài khoản'),
                    ),
                    Text(
                      'Dữ liệu chỉ lưu trên máy này. Bạn có thể đăng nhập sau '
                      'để đồng bộ, công việc hiện có sẽ được giữ lại.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );
  }
}
