import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/widgets/email_summary_panel.dart';

void main() {
  const channel = MethodChannel('quan_ly_ca_nhan/gmail_notifications');
  late List<String> calls;
  late List<Map<String, Object>> stored;
  late bool connected;

  Map<String, Object> record(String id, String package, String app) => {
    'id': id,
    'title': 'Tin $id',
    'body': 'Nội dung $id',
    'receivedAt': DateTime.now().millisecondsSinceEpoch - 1000,
    'packageName': package,
    'appName': app,
  };

  setUp(() {
    calls = [];
    stored = [];
    connected = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'hasNotificationAccess':
              return true;
            case 'getGmailNotifications':
              return stored;
            case 'scanNotifications':
              if (!connected) {
                return null;
              }
              stored = [
                record('a', 'com.google.android.gm', 'Gmail'),
                record('b', 'com.example.bank', 'Ngân hàng'),
              ];
              return {'saved': 2, 'apps': 2, 'skippedOtp': 1};
          }
          return null;
        });
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: EmailSummaryPanel())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('chi quet khi bam nut, lay moi app va loc duoc', (tester) async {
    await open(tester);
    expect(calls, isNot(contains('scanNotifications')));
    expect(find.text('Tin a'), findsNothing);

    await tester.tap(find.byTooltip('Quét thông báo'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call == 'scanNotifications'), hasLength(1));
    expect(find.text('Tin a'), findsOneWidget);
    expect(find.text('Tin b'), findsOneWidget);
    expect(find.textContaining('Đã lấy 2 thông báo'), findsOneWidget);
    expect(find.textContaining('Bỏ qua 1 tin có mã OTP'), findsOneWidget);

    await tester.tap(find.text('Ngân hàng'));
    await tester.pumpAndSettle();
    expect(find.text('Tin a'), findsNothing);
    expect(find.text('Tin b'), findsOneWidget);

    await tester.tap(find.text('Ngân hàng'));
    await tester.pumpAndSettle();
    expect(find.text('Tin a'), findsOneWidget);
  });

  testWidgets('chua ket noi thi bao ro, khong noi la da lay', (tester) async {
    connected = false;
    await open(tester);
    await tester.tap(find.byTooltip('Quét thông báo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa kết nối được'), findsOneWidget);
    expect(find.textContaining('Đã lấy'), findsNothing);
  });
}
