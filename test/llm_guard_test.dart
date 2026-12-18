import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/llm_guard.dart';

void main() {
  const source =
      'Hóa đơn điện tháng 12: hạn thanh toán 25/12. '
      'Lịch họp nhóm 9h sáng thứ Ba, nộp báo cáo lúc 17h30.';

  test('đầu ra dùng đúng ngày giờ trong nguồn thì đạt', () {
    expect(
      LlmGuard.isGrounded('Hóa đơn hạn 25/12, họp lúc 9h sáng.', source),
      isTrue,
    );
  });

  test('đầu ra bịa ngày không có trong nguồn thì không đạt', () {
    expect(LlmGuard.isGrounded('Hạn thanh toán là 30/12.', source), isFalse);
  });

  test('đầu ra bịa giờ không có trong nguồn thì không đạt', () {
    expect(LlmGuard.isGrounded('Họp lúc 14:00 chiều nay.', source), isFalse);
  });

  test('đầu ra không có mốc thời gian nào thì đạt', () {
    expect(LlmGuard.isGrounded('Nên ưu tiên hóa đơn.', source), isTrue);
  });
}
