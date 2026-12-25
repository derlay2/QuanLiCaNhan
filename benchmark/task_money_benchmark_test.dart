// Đo phần "xong việc thì hỏi ghi tiền" khi tên việc KHÔNG ghi số tiền.
// Chạy: flutter test benchmark/task_money_benchmark_test.dart
//
// Lịch sử chi và tên việc do người phát triển viết, số tiền do bộ sinh đặt ra.
// Kết quả cho biết cách ghép tên và cách đoán số tiền chạy ra sao, KHÔNG phải
// độ chính xác với người dùng thật.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/task_money.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

const _users = 200;

/// (ghi chú khoản chi, mức tiền, dao động, số ngày giữa hai lần, tên việc)
const _bills = [
  (
    'Tiền điện',
    450000,
    0.25,
    30,
    [
      'Đóng tiền điện',
      'dong tien dien',
      'Trả hóa đơn điện',
      'Thanh toán điện tháng này',
    ],
  ),
  (
    'Tiền nước',
    120000,
    0.2,
    30,
    ['Đóng tiền nước', 'Nộp tiền nước tháng 12', 'tra tien nuoc'],
  ),
  (
    'Internet FPT',
    220000,
    0.0,
    30,
    ['Trả tiền internet', 'Đóng internet FPT', 'Gia hạn mạng'],
  ),
  (
    'Tiền trọ',
    2500000,
    0.0,
    30,
    ['Đóng tiền trọ', 'Chuyển tiền phòng trọ', 'Trả tiền nhà'],
  ),
  (
    'Học phí tiếng Anh',
    1500000,
    0.0,
    30,
    ['Đóng học phí tiếng Anh', 'Nộp tiền học tiếng Anh', 'Đóng học phí'],
  ),
  ('Đổ xăng', 70000, 0.15, 7, ['Đổ xăng', 'Đi đổ xăng', 'do xang xe']),
  ('Đi chợ', 250000, 0.5, 4, ['Đi chợ', 'Đi chợ mua đồ ăn', 'di cho']),
  ('Cắt tóc', 60000, 0.1, 35, ['Cắt tóc', 'Đi cắt tóc', 'Cắt tóc cuối tuần']),
  (
    'Mua thuốc huyết áp',
    180000,
    0.1,
    30,
    ['Mua thuốc huyết áp cho mẹ', 'Lấy thuốc huyết áp'],
  ),
  ('Ăn trưa', 40000, 0.25, 1, ['Ăn trưa với Nam', 'Ăn trưa cùng nhóm']),
];

const _free = [
  'Họp nhóm', 'Nộp báo cáo', 'Học tiếng Anh', 'Ôn thi tiếng Anh', 'Sửa điện', //
  'Mua điện thoại', 'Gọi điện cho mẹ', 'Uống nước', 'Tưới nước cho cây',
  'Dọn nhà', 'Dọn phòng trọ', 'Gặp chủ trọ', 'Rửa xe', 'Chạy bộ', 'Đọc sách',
  'Viết luận văn', 'Đón con', 'Gửi email cho thầy', 'Hẹn bác sĩ', 'Đo huyết áp',
  'Nấu cơm trưa', 'Ngủ trưa', 'Gội đầu', 'Chờ bạn', 'Cài lại mạng',
  'Kiểm tra internet', 'Nộp đơn xin việc', 'Trả sách thư viện', 'Trả lời khách',
  'Mua vé xem phim', 'Lên kế hoạch tuần', 'Sao lưu dữ liệu', 'Tập gym',
  'Đi thăm ông bà', 'Chuyển lịch họp', 'Đăng ký môn học', 'Phỏng vấn',
  'Thuyết trình đồ án', 'Học từ vựng', 'Cắt cỏ',
];

void main() {
  final now = DateTime(2026, 12, 24, 20);
  TaskModel task(String title) =>
      TaskModel(id: title, title: title, createdAt: now, dueDate: now);

  test('hỏi đúng việc và đoán đúng số tiền', () {
    var due = 0, asked = 0, close = 0, falseAsk = 0, free = 0;
    var error = 0.0;
    final missed = <String, int>{};
    final wrong = <String, int>{};
    for (var u = 0; u < _users; u++) {
      final r = Random(u);
      final history = <ExpenseModel>[];
      final next = <String, int>{};
      for (final (note, base, spread, gap, _) in _bills) {
        final mine = base * (0.6 + r.nextDouble() * 0.8);
        int amount() =>
            (mine * (1 + (r.nextDouble() * 2 - 1) * spread) / 1000).round() *
            1000;
        next[note] = amount();
        for (var k = 1; k <= 5; k++) {
          final date = now.subtract(Duration(days: gap * k + r.nextInt(2)));
          history.add(
            ExpenseModel(
              id: '$note$k',
              amount: amount(),
              categoryId: 'bills',
              date: date,
              createdAt: date,
              note: gap == 30 && r.nextBool()
                  ? '$note tháng ${date.month}'
                  : note,
            ),
          );
        }
      }
      for (final (note, _, _, _, titles) in _bills) {
        final title = titles[r.nextInt(titles.length)];
        due++;
        final offer = TaskMoney.suggest(
          task(title),
          history: history,
          now: now,
        );
        if (offer == null) {
          missed.update(title, (v) => v + 1, ifAbsent: () => 1);
          continue;
        }
        asked++;
        final off = (offer.amount - next[note]!).abs() / next[note]!;
        error += off;
        if (off <= 0.2) {
          close++;
        }
      }
      for (final title in _free) {
        free++;
        if (TaskMoney.suggest(task(title), history: history, now: now) !=
            null) {
          falseAsk++;
          wrong.update(title, (v) => v + 1, ifAbsent: () => 1);
        }
      }
    }
    String percent(num a, num b) => '${(100 * a / b).toStringAsFixed(1)}%';
    // ignore: avoid_print
    print(
      'Việc có tốn tiền: hỏi ${percent(asked, due)} ($asked/$due)\n'
      'Việc không tốn tiền: hỏi nhầm ${percent(falseAsk, free)} '
      '($falseAsk/$free)\n'
      'Số tiền đoán: sai trung bình ${percent(error, asked)}, '
      'lệch không quá 20%: ${percent(close, asked)}\n'
      'Bỏ sót: $missed\nHỏi nhầm: $wrong',
    );
    expect(asked / due, greaterThan(0.5));
    expect(falseAsk / free, lessThan(0.1));
  });
}
