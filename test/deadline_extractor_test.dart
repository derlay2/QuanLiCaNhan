import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/deadline_extractor.dart';

void main() {
  // Chu nhat 06/09/2026, 10:00.
  final now = DateTime(2026, 9, 6, 10, 0);

  test('tach nhieu cong viec tu danh sach co gach dau dong', () {
    final found = DeadlineExtractor.extract(
      '- Nop bao cao ngay 15/9 luc 17 gio\n'
      '- Mua sua ngay mai luc 8 gio 30',
      now: now,
    );

    expect(found, hasLength(2));
    expect(found[0].dueDate, DateTime(2026, 9, 15, 17, 0));
    expect(found[1].dueDate, DateTime(2026, 9, 7, 8, 30));
    expect(found[1].title, 'Mua sua');
  });

  test('bo qua dong khong co ngay gio', () {
    final found = DeadlineExtractor.extract(
      'Cam on ban nhieu nhe.\nNop bao cao ngay 15/9',
      now: now,
    );

    expect(found, hasLength(1));
    expect(found.single.dueDate, DateTime(2026, 9, 15, 23, 59));
  });

  test('bo qua hach chot da qua va cau trung lap', () {
    final found = DeadlineExtractor.extract(
      'Nop bao cao ngay 1/9\n'
      'Nop bao cao ngay 15/9 luc 9 gio\n'
      'Nop bao cao ngay 15/9 luc 9 gio',
      now: now,
    );

    expect(found, hasLength(1));
    expect(found.single.dueDate, DateTime(2026, 9, 15, 9, 0));
  });

  test('van ban rong tra ve danh sach rong', () {
    expect(DeadlineExtractor.extract('   ', now: now), isEmpty);
  });

  test('bo cong viec da co cung ten va han chot', () {
    final found = DeadlineExtractor.extract(
      'Nop bao cao ngay 15/9 luc 9 gio\nHop ngay 16/9 luc 9 gio',
      now: now,
    );
    final existing = [
      TaskModel(
        id: 'a',
        title: 'Nop bao cao',
        createdAt: now,
        dueDate: DateTime(2026, 9, 15, 9, 0),
      ),
    ];

    final remaining = DeadlineExtractor.withoutExisting(found, existing);

    expect(found, hasLength(2));
    expect(remaining, hasLength(1));
    expect(remaining.single.dueDate, DateTime(2026, 9, 16, 9, 0));
  });
}
