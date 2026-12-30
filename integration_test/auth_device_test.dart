// Đăng ký, đăng nhập, đăng xuất trên app thật với máy chủ Firebase giả lập, không
// đụng tới tài khoản thật. Chạy máy chủ giả lập trước:
//   firebase emulators:start --only auth --project demo-quanlicanhan
//   flutter test integration_test/auth_device_test.dart -d emulator-5554
//     --dart-define-from-file=.env
// Gỡ app trên máy ảo trước khi chạy để bắt đầu từ trạng thái chưa đăng nhập.
// Máy hỏi quyền thông báo ở lần đầu, phải bấm Cho phép thì test mới chạy tiếp.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'package:quan_ly_ca_nhan/firebase_options.dart';
import 'package:quan_ly_ca_nhan/main.dart' as app;
import 'package:quan_ly_ca_nhan/screens/login_screen.dart';
import 'package:quan_ly_ca_nhan/screens/root_screen.dart';

const _host = String.fromEnvironment(
  'AUTH_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);
final _email = 'thu${DateTime.now().millisecondsSinceEpoch}@example.com';
const _password = 'mat-khau-thu';

Future<void> _wait(WidgetTester tester, Finder finder, String what) async {
  final watch = Stopwatch()..start();
  while (watch.elapsed < const Duration(seconds: 25)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
  fail('Chờ quá lâu: $what');
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _wait(tester, finder, '$finder');
  await tester.ensureVisible(finder.last);
  await _settle(tester);
  await tester.tap(finder.last);
  await _settle(tester);
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);
Finder _button(String label) => find.widgetWithText(FilledButton, label);

Future<void> _signIn(WidgetTester tester, String password) async {
  await tester.enterText(_field('Email'), _email);
  await tester.enterText(_field('Mật khẩu'), password);
  await _tap(tester, _button('Đăng nhập'));
}

Future<void> _menu(WidgetTester tester, String item) async {
  await _tap(tester, find.byIcon(Icons.account_circle_outlined));
  await _tap(tester, find.text(item));
}

Future<void> _signOut(WidgetTester tester) async {
  await _menu(tester, 'Đăng xuất');
  await _tap(tester, _button('Đăng xuất'));
  await _wait(tester, find.byType(LoginScreen), 'về màn hình đăng nhập');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('đăng ký, đăng nhập, đăng xuất, dùng không tài khoản', (
    tester,
  ) async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } on FirebaseException catch (e) {
      if (e.code != 'duplicate-app') {
        rethrow;
      }
    }
    await FirebaseAuth.instance.useAuthEmulator(_host, 9099);
    // Chỉ thử đăng nhập: không gửi gì tới Firestore thật.
    await FirebaseFirestore.instance.disableNetwork();
    expect(
      FirebaseAuth.instance.currentUser,
      isNull,
      reason: 'Hãy gỡ app trên máy ảo trước khi chạy',
    );

    await app.main();
    final login = find.byType(LoginScreen);
    final root = find.byType(RootScreen);
    await _wait(tester, login, 'màn hình đăng nhập');

    debugPrint('BUOC 1 dang ky');
    await _tap(tester, find.text('Chưa có tài khoản? Đăng ký'));
    await tester.enterText(_field('Email'), _email);
    await tester.enterText(_field('Mật khẩu'), _password);
    await tester.enterText(_field('Nhập lại mật khẩu'), _password);
    await _tap(tester, _button('Đăng ký'));
    await _wait(tester, root, 'vào app sau khi đăng ký');
    expect(FirebaseAuth.instance.currentUser?.email, _email);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    await LocalDb.createTask(title: 'Việc của tài khoản');

    debugPrint('BUOC 2 dang xuat');
    await _signOut(tester);
    expect(FirebaseAuth.instance.currentUser, isNull);
    expect(LocalDb.getAllTasks(), isEmpty);

    debugPrint('BUOC 3 dang ky trung email');
    await _tap(tester, find.text('Chưa có tài khoản? Đăng ký'));
    await tester.enterText(_field('Email'), _email);
    await tester.enterText(_field('Mật khẩu'), _password);
    await tester.enterText(_field('Nhập lại mật khẩu'), _password);
    await _tap(tester, _button('Đăng ký'));
    await _wait(tester, find.text('Email này đã được đăng ký'), 'báo trùng');
    await _tap(tester, find.text('Đã có tài khoản? Đăng nhập'));

    debugPrint('BUOC 4 sai mat khau');
    await _signIn(tester, 'sai-mat-khau');
    await _wait(
      tester,
      find.text('Email hoặc mật khẩu không đúng'),
      'báo sai mật khẩu',
    );
    expect(login, findsOneWidget);

    debugPrint('BUOC 5 quen mat khau');
    await _tap(tester, find.text('Quên mật khẩu?'));
    await _wait(
      tester,
      find.textContaining('thư đặt lại mật khẩu'),
      'báo đã gửi thư',
    );

    debugPrint('BUOC 6 dung khong tai khoan');
    await _tap(tester, find.text('Dùng không cần tài khoản'));
    await _wait(tester, root, 'vào app không tài khoản');
    expect(LocalDb.getAllTasks(), isEmpty);
    await LocalDb.createTask(title: 'Việc lúc chưa đăng nhập');

    debugPrint('BUOC 7 dang nhap lai, gop viec');
    await _menu(tester, 'Đăng nhập để đồng bộ');
    await _wait(tester, login, 'màn hình đăng nhập từ menu');
    await _signIn(tester, _password);
    await _wait(tester, root, 'vào app sau khi đăng nhập');
    expect(FirebaseAuth.instance.currentUser?.uid, uid);
    expect(
      LocalDb.getAllTasks().map((t) => t.title),
      containsAll(['Việc của tài khoản', 'Việc lúc chưa đăng nhập']),
    );

    debugPrint('BUOC 8 dang xuat lan cuoi');
    await _signOut(tester);
    expect(tester.takeException(), isNull);
  });
}
