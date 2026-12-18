import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/database/local_db.dart';
import 'test_helpers.dart';
import 'package:quan_ly_ca_nhan/screens/login_screen.dart';

void main() {
  setUp(() async {
    useMemoryKeyStore();
    final testPath = Directory.systemTemp.createTempSync(
      'quan_ly_ca_nhan_test_',
    );
    await LocalDb.init(path: testPath.path);
    await LocalDb.clearTasks();
  });

  testWidgets('hien thi man hinh dang nhap khi chua xac thuc', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Chào mừng trở lại'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tiếp tục với Google'), findsOneWidget);
  });

  testWidgets('chuyen sang form dang ky', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();

    expect(find.text('Tạo tài khoản'), findsOneWidget);
    expect(find.text('Nhập lại mật khẩu'), findsOneWidget);
    expect(find.text('Đăng ký'), findsOneWidget);
  });
}
