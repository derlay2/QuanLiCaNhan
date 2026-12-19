import 'package:flutter_test/flutter_test.dart';

import 'package:quan_ly_ca_nhan/ai/email_summarizer.dart';
import 'package:quan_ly_ca_nhan/services/gmail_notification_service.dart';

GmailNotification _n(String id, DateTime at, String title, String body) =>
    GmailNotification(
      id: id,
      title: title,
      body: body,
      receivedAt: at,
      packageName: 'com.google.android.gm',
    );

void main() {
  final base = DateTime(2026, 12, 1, 9);

  test('chi lay 5 thong bao moi nhat, moi nhat dung truoc', () {
    final items = [
      for (var i = 0; i < 7; i++)
        _n('$i', base.add(Duration(hours: i)), 'Thư $i', 'Nội dung.'),
    ];
    final picked = EmailSummarizer.latest(items);

    expect(picked.length, 5);
    expect(picked.first.id, '6');
    expect(picked.last.id, '2');
  });

  test(
    'tom tat tung thong bao: lay toi da 10 cai moi nhat, moi nhat dung truoc',
    () {
      final items = [
        for (var i = 0; i < 12; i++)
          _n('$i', base.add(Duration(hours: i)), 'Thư $i', 'Nội dung.'),
      ];
      final targets = EmailSummarizer.summarizeTargets(items);

      expect(targets.length, EmailSummarizer.maxSummarized);
      expect(targets.first.id, '11');
      expect(targets.last.id, '2');
    },
  );

  test('prompt cho tung thong bao chua dung dung mot thong bao', () {
    final item = _n('a', base, 'Hóa đơn điện', 'Số tiền 450.000 đ, hạn 25/12.');
    final prompt = EmailSummarizer.promptForOne(item);

    expect(prompt, contains(EmailSummarizer.lineFor(item)));
    expect(prompt, contains('450.000'));
    expect(prompt, contains('25/12'));
  });

  test('chia thanh nhieu prompt, moi prompt khong vuot ngan sach ky tu', () {
    final items = [
      for (var i = 0; i < 30; i++)
        _n(
          '$i',
          base.add(Duration(hours: i)),
          'Thư số $i',
          'Nội dung rất dài không có dấu chấm ' * 8,
        ),
    ];
    final prompts = EmailSummarizer.batchPrompts(items);

    expect(prompts.length, greaterThan(1));
    for (final prompt in prompts) {
      final lines = prompt.split('\n').where((line) => line.startsWith('- '));
      final size = lines.fold<int>(0, (sum, line) => sum + line.length + 1);
      expect(size, lessThanOrEqualTo(EmailSummarizer.batchChars));
    }
    final all = prompts.join('\n');
    expect(all, contains('- Thư số 29'));
    expect(all, contains('- Thư số 0:'));
  });

  test('bo qua phan thu sau maxBatchedItems va cat tieu de qua dai', () {
    final items = [
      for (var i = 0; i < EmailSummarizer.maxBatchedItems + 5; i++)
        _n('$i', base.add(Duration(minutes: i)), 'T$i', 'x.'),
    ];
    final joined = EmailSummarizer.batchPrompts(items).join('\n');
    final count = RegExp(r'^- T', multiLine: true).allMatches(joined).length;
    expect(count, EmailSummarizer.maxBatchedItems);

    final long = _n('L', base, 'A' * 400, 'Nội dung.');
    final prompt = EmailSummarizer.batchPrompts([long]).single;
    expect(prompt.contains('A' * 161), isFalse);
    expect(prompt.contains('A' * 160), isTrue);
  });

  test('chi lay 2 cau dau cua noi dung', () {
    final line = EmailSummarizer.promptFor([
      _n(
        'a',
        base,
        'Hóa đơn điện',
        'Số tiền là 300.000 đ. Hạn thanh toán 15/12. Cảm ơn bạn đã dùng dịch vụ. Chữ ký cuối.',
      ),
    ]);

    expect(
      line,
      contains('Hóa đơn điện: Số tiền là 300.000 đ. Hạn thanh toán 15/12.'),
    );
    expect(line, isNot(contains('Cảm ơn')));
    expect(line, isNot(contains('Chữ ký')));
  });

  test('nội dung xuống dòng được gộp thành một dòng', () {
    final summary = EmailSummarizer.plainSummary([
      _n('a', base, 'Nộp báo cáo', 'Vui lòng nộp\ntrước 17h. Cảm ơn!'),
    ]);

    expect(summary, contains('Nộp báo cáo: Vui lòng nộp trước 17h. Cảm ơn!'));
  });

  test('không có nội dung thì chỉ hiện tiêu đề', () {
    final summary = EmailSummarizer.plainSummary([
      _n('a', base, 'Chỉ có tiêu đề', '   '),
    ]);

    expect(summary, contains('- Chỉ có tiêu đề'));
    expect(summary, isNot(contains('Chỉ có tiêu đề:')));
  });

  test('câu quá dài bị cắt', () {
    final long = 'a' * 500;
    final summary = EmailSummarizer.plainSummary([_n('a', base, 'Dài', long)]);

    expect(summary, contains('...'));
    expect(summary.length, lessThan(300));
  });

  test('ghi rõ số thông báo bị ẩn khi có hơn 5', () {
    final items = [
      for (var i = 0; i < 8; i++)
        _n('$i', base.add(Duration(hours: i)), 'Thư $i', 'Nội dung.'),
    ];
    final summary = EmailSummarizer.plainSummary(items);

    expect(summary, contains('Có 8 thông báo Gmail'));
    expect(summary, contains('... và 3 thông báo khác.'));
  });
}
