import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

void main() {
  final now = DateTime(2026, 12, 25, 9);

  TaskModel task(String id, String title) => TaskModel(
    id: id,
    title: title,
    createdAt: now,
    dueDate: DateTime(2026, 12, 26, 15),
  );
  final tasks = [task('t1', 'Họp nhóm'), task('t2', 'Đi bơi')];
  ScheduleReply reply(String text) => ScheduleChat.reply(
    text,
    tasks,
    now: now,
    data: LifeData(tasks: tasks, expenses: const [], now: now),
    history: const [],
  );

  test('bản Dart cho cùng kết quả với bản Python đã huấn luyện', () {
    final cases =
        jsonDecode(File('test/fixtures/hieu_cau.json').readAsStringSync())
            as List;
    expect(cases, isNotEmpty);
    for (final item in cases.cast<Map<String, dynamic>>()) {
      expect(
        SentenceModel.instance!.tellProbability(item['cau'] as String),
        closeTo(item['tell'] as num, 0.001),
        reason: item['cau'] as String,
      );
      for (final head in ['intent', 'expense', 'task']) {
        final actual = SentenceModel.instance!.probabilities(
          item['cau'] as String,
          head,
        );
        final expected = (item[head] as List).cast<num>();
        expect(actual.length, expected.length);
        for (var i = 0; i < actual.length; i++) {
          expect(
            actual[i],
            closeTo(expected[i], 0.001),
            reason: '${item['cau']} / $head / $i',
          );
        }
      }
    }
  });

  testWidgets('mô hình nằm trong gói app và nạp được', (tester) async {
    final loaded = SentenceModel.instance;
    addTearDown(() => SentenceModel.instance = loaded);
    SentenceModel.instance = null;
    await tester.runAsync(SentenceModel.load);
    expect(SentenceModel.instance, isNotNull);
  });

  test('danh mục chi: hiểu từ mà bộ từ khóa không có', () {
    String? guess() =>
        CategoryLearner.guess('niềng răng', isIncome: false, history: const []);
    expect(guess(), 'health');
  });

  test('chưa nạp mô hình thì app vẫn chạy bằng luật', () {
    final loaded = SentenceModel.instance;
    addTearDown(() => SentenceModel.instance = loaded);
    SentenceModel.instance = null;
    expect(SentenceModel.expenseCategory('phở bò'), isNull);
    expect(reply('Thêm Nộp báo cáo mai 17h').action, isNotNull);
  });

  test('trợ lý ghi khoản chi từ câu tự nhiên, chờ xác nhận', () {
    final action = reply('Sáng nay cà phê 35k').action!;
    expect(action.kind, ScheduleActionKind.money);
    expect(action.money!.amount, 35000);
    expect(action.money!.isIncome, isFalse);
    expect(action.money!.categoryId, 'food');
  });

  test('khoản tiền ở ngày sắp tới là việc cần làm, không phải đã chi', () {
    final action = reply('Mai đóng tiền điện 500k').action;
    expect(action?.kind, isNot(ScheduleActionKind.money));
  });

  test('dời việc bằng câu không theo mẫu lệnh', () {
    final action = reply('Hoãn họp nhóm tới thứ 2').action!;
    expect(action.kind, ScheduleActionKind.move);
    expect(action.taskId, 't1');
    // Câu không nói giờ thì giữ giờ cũ của việc.
    expect(action.dueDate, DateTime(2026, 12, 28, 15));
    expect(
      reply('Dời họp nhóm sang thứ 2').action!.dueDate,
      DateTime(2026, 12, 28, 15),
    );
    expect(
      reply('Dời họp nhóm sang thứ 2 lúc 9h').action!.dueDate,
      DateTime(2026, 12, 28, 9),
    );
  });

  test('hủy việc bằng câu không theo mẫu lệnh', () {
    final action = reply('Thôi không đi bơi nữa').action!;
    expect(action.kind, ScheduleActionKind.cancel);
    expect(action.taskId, 't2');
  });

  test('việc không có ngày giờ vẫn được đề nghị thêm', () {
    final action = reply('Phải viết báo cáo tháng').action!;
    expect(action.kind, ScheduleActionKind.add);
    expect(action.dueDate, isNull);
    expect(action.categoryId, 'work');
  });

  test('số không phải tiền thì không thành khoản chi', () {
    for (final text in [
      'gọi 0912345678',
      'nặng 65kg cao 170',
      'đặt ngân sách 3tr',
      'chạy bộ 5km',
    ]) {
      expect(
        reply(text).action?.kind,
        isNot(ScheduleActionKind.money),
        reason: text,
      );
    }
  });

  test('rút tiền không phải khoản chi', () {
    expect(reply('Rút 1tr').action, isNull);
    expect(reply('Rút 1tr').text, contains('tiền mặt'));
  });

  test('câu hỏi thiếu dấu hỏi và việc đã làm không thành việc mới', () {
    expect(reply('chiều nay rảnh không').action, isNull);
    expect(reply('nộp báo cáo rồi nhé').action, isNull);
  });

  test('câu ngoài phạm vi không tạo hành động nào', () {
    expect(reply('Kể chuyện cười đi').action, isNull);
  });
}
