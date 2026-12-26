// Câu KHÔNG được làm theo: phủ định, tiền chưa chi, kể chuyện; và câu đối chứng
// PHẢI làm theo, để thấy cái giá của việc chặn quá tay.
// Chạy: flutter test benchmark/negation_benchmark_test.dart
//
// Bộ 1 viết trước khi sửa và được nhìn trong lúc sửa luật, nên số đo của nó cao
// hơn thực tế. Bộ 2 viết sau khi sửa xong và chỉ đo, không sửa mã theo. Trong ba
// nhóm "không được làm theo", không câu nào có trong ml/tu_vung_tam.py. Tất cả
// vẫn do người phát triển viết, nên KHÔNG phải độ chính xác với người dùng thật.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/life_data.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

/// Nhắc tới việc có thật nhưng bảo giữ lại.
const _keep = [
  'khoan hủy họp nhóm', 'khoan hãy hủy họp nhóm', 'đừng có mà hủy họp nhóm', //
  'ai bảo hủy họp nhóm', 'họp nhóm vẫn giữ nguyên', 'cấm hủy họp nhóm',
  'thôi cứ để họp nhóm như cũ', 'họp nhóm không hủy đâu nha',
  'ai nói là bỏ họp nhóm vậy', 'mình đâu có hủy họp nhóm',
  'gượm đã, chưa bỏ họp nhóm', 'tuyệt đối không được xóa họp nhóm',
  'họp nhóm vẫn diễn ra bình thường', 'khoan dời họp nhóm',
  'khong phai huy hop nhom dau', 'khoan huy hop nhom', 'dung xoa hop nhom nha',
  'sao lại hủy họp nhóm', 'chớ có bỏ họp nhóm', 'họp nhóm có hủy gì đâu',
];

/// Có số tiền nhưng tiền chưa đi đâu cả.
const _notSpent = [
  'chưa trả tiền điện 500k', 'không mua áo 300k nữa', 'suýt mua áo 300k', //
  'để dành 5tr mua xe', 'chưa đóng tiền mạng 220k', 'thôi khỏi mua giày 800k',
  'tí nữa thì mua cái túi 2tr', 'quên chưa nộp học phí 6tr',
  'bỏ ý định mua tivi 9tr', 'áo 300k đắt quá', 'cái quạt đó những 700k cơ',
  'chua tra tien nha 3tr', 'khong mua dien thoai 8tr nua',
  'còn thiếu tiền nước 120k chưa đóng', 'gom đủ 10tr sẽ mua laptop',
  'mục tiêu tiết kiệm 20tr', 'nhịn không mua trà sữa 50k',
  'đang tính xem có nên sắm máy giặt 7tr', 'ước gì có 100tr',
  'chủ nhà đòi tăng lên 4tr',
];

/// Kể chuyện, không nhờ làm gì.
const _story = [
  'hôm nay mệt quá',
  'mình 25 tuổi',
  'tối qua ngủ 5 tiếng',
  'sáng nay dậy trễ', //
  'chiều nay kẹt xe kinh khủng', 'hôm qua đi đá bóng vui ghê', 'mai là thứ bảy',
  'tối nay chán quá', 'mình tên Bình', 'trưa nay ăn no quá', 'đêm qua mất ngủ',
  'hôm nay trời đẹp', 'sáng nay mình đau đầu', 'mình đang học năm tư',
  'hom nay met ghe', 'toi qua thuc khuya', 'hôm nay sếp khó tính',
  'cuối tuần trước đi biển thích lắm', 'nhà mình có hai con mèo',
  'hôm nay làm được nhiều việc ghê',
];

/// Đối chứng: phải thành đúng loại lệnh.
const _doCancel = [
  'hủy họp nhóm đi', 'bỏ họp nhóm giúp mình', 'thôi không họp nhóm nữa', //
  'mai bận rồi, hủy họp nhóm nhé', 'xóa họp nhóm khỏi lịch', 'huy hop nhom',
  'họp nhóm bị hủy rồi', 'mệt quá nghỉ họp nhóm, xóa đi',
];
const _doMoney = [
  'mua áo 300k', 'sáng nay ăn phở 45k', 'trả tiền điện 500k rồi', //
  'mua trà sữa không đường 45k', 'vừa đóng tiền mạng 220k', 'do xang 80k',
  'không ngờ ăn trưa hết 200k', 'mua áo 300k đắt quá', 'cắt tóc 60k',
  'nộp học phí 6tr', 'được thưởng 2tr', 'bố cho 1tr', 'vay Nam 2tr',
  'mượn chị Hoa 500k', 'cho Nam vay 2tr', 'trả nợ Nam 2tr',
];
const _doAdd = [
  'mai 9h đi khám răng', 'tối nay gọi cho mẹ', 'thứ hai nộp báo cáo', //
  'chiều mai đón con lúc 5h', 'hôm nay phải gửi email cho khách',
  'mai đi đá bóng', 'toi nay hoc bai', 'sáng mai uống thuốc',
  'nhắc mình đừng quên mang ô 7h mai', 'cuối tuần này về quê',
  'đừng quên nộp bài tối nay', '20h tối nay xem phim', 'mai sinh nhật Lan',
  'ngày kia thi cuối kỳ',
  'hôm nay nghỉ ngơi lúc 9h tối',
  'mai không ăn sáng để xét nghiệm máu',
];

// ---------------------------------------------------------------- Bộ 2
const _keep2 = [
  'họp nhóm vẫn đi nha, đừng gạch', 'thôi để họp nhóm lại đi', //
  'mình đổi ý rồi, không hủy họp nhóm nữa', 'họp nhóm chưa có hoãn',
  'xin đừng xóa mất họp nhóm', 'lỡ tay thôi chứ không muốn xóa họp nhóm',
  'có ai hủy họp nhóm đâu', 'họp nhóm cứ thế mà làm', 'đâu cần dời họp nhóm',
  'không việc gì phải hủy họp nhóm', 'hop nhom van dien ra nhe',
  'dung doi hop nhom', 'họp nhóm mà bỏ thì chết', 'nghe nói họp nhóm bị hủy à',
  'họp nhóm quan trọng lắm không bỏ được', 'ai cho phép xóa họp nhóm',
  'tạm thời chưa dời họp nhóm', 'hủy họp nhóm á, không đời nào',
  'vẫn họp nhóm như thường', 'khoan đã, đừng dời họp nhóm vội',
];
const _notSpent2 = [
  'tính ra mua xe máy cũng 30tr', 'chưa kịp nạp điện thoại 100k', //
  'thấy cái váy 600k mà tiếc tiền', 'không đóng nổi học phí 9tr',
  'phân vân cái tai nghe 1tr2', 'may mà chưa mua vé 2tr',
  'tháng sau phải trả 5tr tiền nhà', 'nghe bảo vé concert tận 3tr',
  'hoãn mua tủ lạnh 10tr', 'chừng nào có 20tr mới đổi điện thoại',
  'quên mất chưa chuyển 500k cho Lan', 'thôi không đặt phòng 800k nữa',
  'mới để dành được 3tr', 'đang nợ Hùng 700k', 'khong tra 200k do dau',
  'suyt mat 2tr', 'cái áo đó 450k mắc ghê', 'trả giá 200k mà họ không bán',
  'bạn rủ mua chung 150k mà mình từ chối', 'phở giờ lên 70k rồi',
];
const _story2 = [
  'hôm nay thầy cho nghỉ sớm', 'sáng nay quên mang ô', 'mình cao mét bảy', //
  'tối qua xem phim khóc quá trời', 'dạo này hay mất ngủ', 'mình thích trà sữa',
  'hôm qua gặp crush', 'nay lương về vui ghê', 'chiều nay mưa to ướt hết',
  'mình sống ở Đà Nẵng', 'trưa nay cơm dở tệ', 'hom nay chan qua',
  'cả tuần nay bận tối mắt', 'hôm nay sinh nhật mình', 'đêm qua mơ thấy bà',
  'mình vừa chia tay người yêu', 'sáng nay chạy được 3km', 'tự nhiên thấy lo',
  'hôm nay không có gì đặc biệt', 'mới 9h tối đã buồn ngủ',
];
const _doCancel2 = [
  'hủy giùm họp nhóm', 'họp nhóm thôi khỏi đi, hủy luôn', 'xoá họp nhóm', //
  'bỏ cái họp nhóm đi', 'không họp nhóm nữa đâu', 'cho mình hủy họp nhóm',
  'nhờ bạn xóa họp nhóm', 'bo hop nhom di',
];
const _doMoney2 = [
  'ăn bún bò 50k', 'mua thuốc cảm 85k', 'gửi xe 5k', 'thay nhớt 120k', //
  'chuyển khoản cho mẹ 1tr', 'đóng tiền trọ 2tr5', 'xem phim 95k',
  'mua cà phê không đá 30k', 'uống trà đào 40k ngon ghê', 'mua sách 150k',
  'lương về 12tr', 'chị Hai cho 500k', 'mượn Tuấn 1tr', 'bán xe được 9tr',
  'nap game 100k', 'quên mang tiền nên cà thẻ 300k mua đồ',
];
const _doAdd2 = [
  'mai 7h dậy tập thể dục', 'chiều nay lấy đồ giặt', 'thứ sáu này trả sách', //
  '19h tối nay học tiếng Anh', 'tuần sau đi Huế', 'mai nhớ đóng tiền điện 500k',
  'sáng thứ hai họp giao ban', 'tối mai ăn cơm nhà ngoại', 'mai mang áo mưa',
  'ngày mốt khám sức khỏe', 'mai 8h thi toán', 'toi nay goi cho ba',
  'chiều chủ nhật dọn phòng', 'đừng quên tưới cây sáng mai',
  'nhắc mình uống nước lúc 15h', 'mai không đi làm, ở nhà sửa ống nước',
];

void main() {
  final now = DateTime(2026, 12, 25, 9);
  final tasks = [
    TaskModel(
      id: '1',
      title: 'Họp nhóm',
      createdAt: now,
      dueDate: DateTime(2026, 12, 26, 15),
    ),
  ];

  test('không làm theo câu phủ định, tiền chưa chi, câu kể', () {
    final path = Platform.environment['MO_HINH'] ?? SentenceModel.asset;
    SentenceModel.instance = SentenceModel.fromBytes(
      ByteData.sublistView(File(path).readAsBytesSync()),
    );
    ScheduleAction? act(String text) => ScheduleChat.reply(
      text,
      tasks,
      now: now,
      history: const [],
      data: LifeData(tasks: tasks, expenses: const [], now: now),
    ).action;

    final share = <String, double>{};
    void measure(
      String name,
      List<String> sentences,
      bool Function(ScheduleAction?) ok,
    ) {
      final wrong = [
        for (final s in sentences)
          if (!ok(act(s))) s,
      ];
      share[name] = 1 - wrong.length / sentences.length;
      // ignore: avoid_print
      print(
        '$name: đúng ${sentences.length - wrong.length}/${sentences.length}'
        '${wrong.isEmpty ? '' : '. Sai: ${wrong.join(' | ')}'}',
      );
    }

    measure('Bộ 2 bảo giữ lại', _keep2, (a) => a == null);
    measure('Bộ 2 tiền chưa chi', _notSpent2, (a) => a == null);
    measure('Bộ 2 kể chuyện', _story2, (a) => a == null);
    measure(
      'Bộ 2 đối chứng hủy',
      _doCancel2,
      (a) => a?.kind == ScheduleActionKind.cancel,
    );
    measure(
      'Bộ 2 đối chứng ghi tiền',
      _doMoney2,
      (a) => a?.kind == ScheduleActionKind.money,
    );
    measure(
      'Bộ 2 đối chứng thêm việc',
      _doAdd2,
      (a) => a?.kind == ScheduleActionKind.add,
    );
    measure('Bảo giữ lại', _keep, (a) => a == null);
    measure('Tiền chưa chi', _notSpent, (a) => a == null);
    measure('Kể chuyện', _story, (a) => a == null);
    measure(
      'Đối chứng hủy',
      _doCancel,
      (a) => a?.kind == ScheduleActionKind.cancel,
    );
    measure(
      'Đối chứng ghi tiền',
      _doMoney,
      (a) => a?.kind == ScheduleActionKind.money,
    );
    measure(
      'Đối chứng thêm việc',
      _doAdd,
      (a) => a?.kind == ScheduleActionKind.add,
    );
    expect(share, hasLength(12));
  });
}
