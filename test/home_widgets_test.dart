import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/widgets/home/home_widgets.dart';

void main() {
  testWidgets('bo loc goi callback khi duoc chon', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeFilterChip(
            label: 'Hôm nay',
            selected: false,
            onSelected: () => taps++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Hôm nay'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('trang thai trong hien thong bao phu hop', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeEmptyState(hasTasks: false))),
    );
    expect(find.text('Chưa có công việc nào'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeEmptyState(hasTasks: true))),
    );
    expect(find.text('Không có việc phù hợp'), findsOneWidget);
  });

  testWidgets('chon ngay tren lich goi callback voi ngay do', (tester) async {
    DateTime? picked;
    final month = DateTime(2026, 12, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReminderCalendar(
              focusedMonth: month,
              selectedDate: month,
              tasks: const [],
              onPreviousMonth: () {},
              onNextMonth: () {},
              onDateSelected: (date) => picked = date,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('15').first);
    await tester.pump();
    expect(picked?.day, 15);
    expect(picked?.month, 12);
  });
}
