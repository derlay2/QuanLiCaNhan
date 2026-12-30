import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:quan_ly_ca_nhan/screens/login_screen.dart';
import 'package:quan_ly_ca_nhan/services/auth_service.dart';
import 'package:quan_ly_ca_nhan/utils/auth_errors.dart';

class _FakeAuth extends AuthActions {
  final calls = <String>[];
  Object? error;
  Completer<void>? gate;

  Future<void> _do(String call) async {
    calls.add(call);
    await gate?.future;
    if (error != null) {
      throw error!;
    }
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _do('in $email $password');
  @override
  Future<void> register(String email, String password) =>
      _do('up $email $password');
  @override
  Future<void> signInWithGoogle() => _do('google');
  @override
  Future<void> sendPasswordReset(String email) => _do('reset $email');
}

GoogleSignInException _google(
  GoogleSignInExceptionCode code, [
  String? description,
]) => GoogleSignInException(code: code, description: description);

void main() {
  group('Câu báo lỗi', () {
    test('email hợp lệ và không hợp lệ', () {
      for (final ok in ['a@b.vn', ' ten.ban+1@truong.edu.vn ']) {
        expect(isValidEmail(ok), isTrue, reason: ok);
      }
      for (final bad in ['', 'a@', '@b.vn', 'a@b', 'a b@c.vn', 'a@b..vn']) {
        expect(isValidEmail(bad), isFalse, reason: bad);
      }
    });

    test('Google: tự hủy thì im lặng, bị từ chối thì phải báo', () {
      const canceled = GoogleSignInExceptionCode.canceled;
      for (final d in [
        null,
        'activity is cancelled by the user.',
        '[16] Cancelled by user.',
      ]) {
        expect(googleSignInErrorMessage(_google(canceled, d)), isNull);
      }
      expect(
        googleSignInErrorMessage(
          _google(canceled, '[16] Account reauth failed.'),
        ),
        contains('chưa xác nhận được ứng dụng'),
      );
    });

    test('Google: mọi mã khác đều có câu báo', () {
      for (final code in GoogleSignInExceptionCode.values) {
        if (code != GoogleSignInExceptionCode.canceled) {
          expect(googleSignInErrorMessage(_google(code)), isNotEmpty);
        }
      }
      expect(
        googleSignInErrorMessage(
          _google(
            GoogleSignInExceptionCode.unknownError,
            'No credential available: x',
          ),
        ),
        contains('chưa có tài khoản Google'),
      );
    });

    test('Firebase: lỗi lạ không lộ câu tiếng Anh', () {
      final message = firebaseAuthErrorMessage(
        FirebaseAuthException(code: 'abc', message: 'Something went wrong'),
      );
      expect(message, isNot(contains('Something')));
      expect(message, contains('abc'));
      expect(
        firebaseAuthErrorMessage(FirebaseAuthException(code: 'user-disabled')),
        'Tài khoản này đã bị khóa',
      );
    });
  });

  group('Màn hình đăng nhập', () {
    late _FakeAuth auth;
    setUp(() => auth = _FakeAuth());

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    Finder submit(String label) => find.widgetWithText(FilledButton, label);

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: LoginScreen(actions: auth)));
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> goRegister(WidgetTester tester) =>
        tap(tester, find.text('Chưa có tài khoản? Đăng ký'));

    testWidgets('đăng nhập bằng email, bỏ khoảng trắng thừa', (tester) async {
      await open(tester);
      await tester.enterText(field('Email'), ' a@b.vn ');
      await tester.enterText(field('Mật khẩu'), 'matkhau');
      await tap(tester, submit('Đăng nhập'));
      expect(auth.calls, ['in a@b.vn matkhau']);
    });

    testWidgets('email hoặc mật khẩu sai dạng thì không gửi đi', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(field('Email'), 'a@');
      await tester.enterText(field('Mật khẩu'), '123');
      await tap(tester, submit('Đăng nhập'));
      expect(auth.calls, isEmpty);
      expect(find.text('Nhập email hợp lệ'), findsOneWidget);
      expect(find.text('Mật khẩu cần có ít nhất 6 ký tự'), findsOneWidget);
    });

    testWidgets('đăng ký: hai mật khẩu phải khớp', (tester) async {
      await open(tester);
      await goRegister(tester);
      await tester.enterText(field('Email'), 'a@b.vn');
      await tester.enterText(field('Mật khẩu'), 'matkhau');
      await tester.enterText(field('Nhập lại mật khẩu'), 'khac123');
      await tap(tester, submit('Đăng ký'));
      expect(auth.calls, isEmpty);
      expect(find.text('Mật khẩu nhập lại không khớp'), findsOneWidget);

      await tester.enterText(field('Nhập lại mật khẩu'), 'matkhau');
      await tap(tester, submit('Đăng ký'));
      expect(auth.calls, ['up a@b.vn matkhau']);
    });

    testWidgets('đổi qua lại giữ chữ đã gõ và xóa dòng báo lỗi', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(field('Email'), 'a@b.vn');
      await tester.enterText(field('Mật khẩu'), '123');
      await tap(tester, submit('Đăng nhập'));
      expect(find.text('Mật khẩu cần có ít nhất 6 ký tự'), findsOneWidget);
      await goRegister(tester);
      expect(find.text('Mật khẩu cần có ít nhất 6 ký tự'), findsNothing);
      expect(find.text('a@b.vn'), findsOneWidget);
    });

    testWidgets('báo lỗi rồi bấm lại được', (tester) async {
      await open(tester);
      auth.error = FirebaseAuthException(code: 'invalid-credential');
      await tester.enterText(field('Email'), 'a@b.vn');
      await tester.enterText(field('Mật khẩu'), 'matkhau');
      await tap(tester, submit('Đăng nhập'));
      expect(find.text('Email hoặc mật khẩu không đúng'), findsOneWidget);
      await tap(tester, submit('Đăng nhập'));
      expect(auth.calls, hasLength(2));
    });

    testWidgets('Google từ chối ứng dụng thì có câu báo, tự hủy thì không', (
      tester,
    ) async {
      await open(tester);
      auth.error = _google(GoogleSignInExceptionCode.canceled);
      await tap(tester, find.text('Tiếp tục với Google'));
      expect(find.byType(SnackBar), findsNothing);
      auth.error = _google(
        GoogleSignInExceptionCode.canceled,
        '[16] Account reauth failed.',
      );
      await tap(tester, find.text('Tiếp tục với Google'));
      expect(find.textContaining('chưa xác nhận được'), findsOneWidget);
    });

    testWidgets('quên mật khẩu: cần email, chỉ gửi một lần, lỗi nào cũng báo', (
      tester,
    ) async {
      await open(tester);
      final forgot = find.text('Quên mật khẩu?');
      await tap(tester, forgot);
      expect(auth.calls, isEmpty);

      await tester.enterText(field('Email'), 'a@b.vn');
      auth.gate = Completer<void>();
      await tester.tap(forgot);
      await tester.pump();
      await tester.tap(forgot, warnIfMissed: false);
      await tester.pump();
      expect(auth.calls, ['reset a@b.vn']);
      auth.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('thư đặt lại mật khẩu'), findsOneWidget);

      auth
        ..gate = null
        ..error = StateError('hỏng');
      await tap(tester, forgot);
      expect(find.textContaining('Không thể kết nối'), findsOneWidget);
    });

    testWidgets('logo không bị kéo dãn', (tester) async {
      await open(tester);
      final logo = find.ancestor(
        of: find.byIcon(Icons.checklist_rounded),
        matching: find.byType(Container),
      );
      expect(tester.getSize(logo.first), const Size(64, 64));
    });
  });
}
