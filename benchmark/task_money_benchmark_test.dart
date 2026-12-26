// Đo phần "xong việc thì hỏi ghi tiền": đoán từ lịch sử khi tên việc không ghi
// số tiền, và hỏi nhầm hay không khi tên việc có con số.
// Chạy: flutter test benchmark/task_money_benchmark_test.dart
//
// Lịch sử chi và tên việc do người phát triển viết, số tiền do bộ sinh đặt ra.
// Kết quả cho biết cách ghép tên và cách đoán số tiền chạy ra sao, KHÔNG phải
// độ chính xác với người dùng thật.

import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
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

/// Có con số nhưng xong việc thì không có đồng nào ra vào.
const _numbersNotPaid = [
  'Đi bộ 10000 bước',
  'Đi bộ 10.000 bước',
  'Học 1000 từ vựng',
  'Chạy 5000 mét', //
  'Chạy 5k', 'Chạy bộ 10k', 'Viết bài 2.000 từ', 'Đọc 20.000 chữ',
  'Bơi 1.000 m', 'Đạt 10k view', 'Lên 5k follow', 'Đốt 1.500 calo',
  'Báo cáo doanh thu 500 triệu', 'Lập kế hoạch bán hàng 50 triệu',
  'Tìm phòng trọ dưới 3tr', 'Hủy đơn hàng 300k', 'Họp bàn ngân sách 100tr',
  'Đặt mục tiêu 20tr', 'Tiết kiệm 5tr', 'Để dành 2tr', 'Hỏi giá tủ lạnh 7tr',
  'So sánh laptop 15tr và 20tr', 'Khảo sát 2000 người', 'In 1000 tờ rơi',
  'Kiểm kho 5.000 sản phẩm', 'Gọi khách nợ 12tr', 'Nhắc Nam trả 500k',
  'Duyệt chi 30tr', 'Soạn hợp đồng 200 triệu', 'Gửi báo giá 45tr cho khách',
  'Làm slide doanh số 3 tỷ', 'Xem nhà 2 tỷ', 'Xem xe 40tr',
  'Thương lượng lương 20tr', 'Kiểm tra giao dịch 2tr', 'Đăng bán xe 10tr',
  'Tính lãi vay 100tr', 'Dự toán sửa nhà 80tr', 'Phân tích đơn 300k',
  'Khiếu nại đơn 250k', 'Nộp bài 3.000 chữ', 'Trồng 2000 cây',
];

/// Đối chứng: có ghi số tiền và xong việc là tiền ra vào thật.
const _numbersPaid = [
  'Đóng tiền điện 500k', 'Ăn tối với Lan 300k', 'Khám răng 600 nghìn', //
  'Đổ xăng 80k', 'Xem phim 180k', 'Đi Grab ra sân bay 250k',
  'Cà phê với khách 120k', 'Đặt cọc phòng 1tr5', 'Trả nợ anh Tuấn 1tr',
  'Mua nhà 2 tỷ', 'Nhận lương 15tr', 'Mua quà sinh nhật 450.000đ',
  'Đóng tiền internet 199.000', 'Mua gạo 200000', 'Cắt tóc 60k',
  'Nộp học phí 6tr', 'Sửa xe 350k', 'Mừng cưới Hoa 1tr', 'Mua 2 vé tàu 900k',
  'Đi chợ 300k', 'Rửa xe 50k', 'Gửi mẹ 2tr', 'Đóng quỹ lớp 100k',
  'Tiêm vắc xin 1tr2', 'Nạp điện thoại 100k', 'Họp lớp 300k',
];

/// Bộ 2 viết sau lần sửa đầu, khi chỉ có danh sách từ cấm: app hỏi nhầm 13/20.
/// Vì vậy mới đổi sang cách tìm dấu hiệu trả tiền, nên bộ này không còn khách
/// quan nữa.
const _numbersNotPaid2 = [
  'Leo 1000 bậc thang', 'Gõ 50000 ký tự', 'Nhảy dây 2000 cái', 'Đi 8k bước', //
  'Uống 2000 ml nước', 'Nhập 1.200 dòng dữ liệu', 'Họp chốt giá 30tr',
  'Gặp sếp xin tăng lương 2tr', 'Đọc hợp đồng 1 tỷ', 'Đối chiếu công nợ 15tr',
  'Chờ khách chuyển 5tr', 'Ước lượng chi phí 40tr', 'Gửi email đòi nợ 3tr',
  'Tham khảo tour 6tr', 'Chụp ảnh cái áo 300k để đăng', 'Theo dõi cổ phiếu 50k',
  'Lên danh sách quà dưới 200k', 'Xác nhận đơn 700k', 'Học về thuế 10tr',
  'Backup 20000 file',
];
const _numbersPaid2 = [
  'Đi spa 500k', 'Đặt bánh sinh nhật 350k', 'Thay màn hình điện thoại 1tr8', //
  'Biếu ông bà 1tr', 'Ăn lẩu với lớp 250k', 'Đóng bảo hiểm 800k', 'Vá xe 30k',
  'Mua sữa cho con 420.000đ', 'Đặt vé máy bay 2tr3', 'Trả góp xe 2tr',
  'Thuê sân bóng 400k', 'Giặt đồ 60k', 'Nhận tiền thưởng 3tr',
  'Đổi bình gas 450k', 'Nộp phạt 200k',
];

/// Bộ 3 viết sau khi đổi cách làm và chỉ đo, không sửa mã theo kết quả.
const _numbersNotPaid3 = [
  'Trình sếp phương án 90tr', 'Phỏng vấn vị trí lương 18tr', //
  'Cập nhật bảng giá 250k', 'Dọn kho hàng 60tr', 'Chép 3000 dòng code',
  'Bàn giao hồ sơ vay 2 tỷ', 'Đếm lại quỹ lớp 1tr5', 'Hẹn xem mặt bằng 25tr',
  'Rà soát chi phí quý 300 triệu', 'Livestream chốt 100 đơn 50k',
  'Cân nhắc đổi laptop 25tr', 'Tập 500 cái gập bụng', 'Hỏi mẹ khoản 5tr',
  'Đọc review tai nghe 900k', 'Quay video đạt 100k view', 'Đi bộ 6000 bước',
  'Thuyết trình dự án 1 tỷ', 'Ký nhận hàng 700k đã thanh toán',
  'Nghe tư vấn bảo hiểm 12tr', 'Vẽ poster giải thưởng 10tr',
];
const _numbersPaid3 = [
  'Uống bia với đồng nghiệp 200k', 'Làm nail 250k', 'Đi massage 300k', //
  'Đi xe khách về quê 180k', 'Mua vé số 20k', 'Trám răng 400k',
  'Đóng học thêm cho con 1tr2', 'Đi siêu thị 700k', 'Thay lốp xe 550k',
  'Liên hoan công ty 350k', 'Bơm mực máy in 120k', 'Gửi tiền về quê 3tr',
  'Photo tài liệu 40k', 'Đi câu cá 150k', 'Khám mắt 200k',
];

void main() {
  // Như app thật: có mạng nơ-ron đi kèm.
  setUpAll(
    () => SentenceModel.instance = SentenceModel.fromBytes(
      ByteData.sublistView(File(SentenceModel.asset).readAsBytesSync()),
    ),
  );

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

  test('tên việc có con số', () {
    bool asks(String title) =>
        TaskMoney.suggest(task(title), history: const [], now: now) != null;
    final wrong = _numbersNotPaid.where(asks).toList();
    final missed = _numbersPaid.where((t) => !asks(t)).toList();
    // ignore: avoid_print
    print(
      'Có số nhưng không phải trả tiền: hỏi nhầm ${wrong.length}/'
      '${_numbersNotPaid.length}: $wrong\n'
      'Có số tiền thật: hỏi ${_numbersPaid.length - missed.length}/'
      '${_numbersPaid.length}, bỏ sót $missed\n'
      'Bộ 2, không phải trả tiền: hỏi nhầm '
      '${_numbersNotPaid2.where(asks).length}/${_numbersNotPaid2.length}: '
      '${_numbersNotPaid2.where(asks).toList()}\n'
      'Bộ 2, trả tiền thật: hỏi '
      '${_numbersPaid2.where(asks).length}/${_numbersPaid2.length}\n'
      'Bộ 3, không phải trả tiền: hỏi nhầm '
      '${_numbersNotPaid3.where(asks).length}/${_numbersNotPaid3.length}: '
      '${_numbersNotPaid3.where(asks).toList()}\n'
      'Bộ 3, trả tiền thật: hỏi '
      '${_numbersPaid3.where(asks).length}/${_numbersPaid3.length}, bỏ sót '
      '${_numbersPaid3.where((t) => !asks(t)).toList()}',
    );
  });
}
