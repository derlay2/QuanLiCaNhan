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

  test('cùng một giờ viết khác dạng (15h và 15:00) thì đạt', () {
    const src = 'Họp vào 15:00 ngày 22/12.';
    expect(LlmGuard.isGrounded('Họp lúc 15h ngày 22/12.', src), isTrue);
    expect(LlmGuard.isGrounded('Họp lúc 15:00 ngày 22/12.', src), isTrue);
  });

  test('giờ khác với nguồn thì không đạt, kể cả khi viết dạng 9h', () {
    const src = 'Họp vào 15:00 ngày 22/12.';
    expect(LlmGuard.isGrounded('Họp lúc 9h ngày 22/12.', src), isFalse);
    expect(LlmGuard.unmatchedTokens('Họp lúc 9h ngày 22/12.', src), ['9h']);
  });

  test(
    'câu có chủ đề không có trong nguồn (không có ngày giờ) thì không đạt',
    () {
      const src = 'Xác nhận đơn hàng #4821. Đơn hàng đã được xác nhận.';
      expect(
        LlmGuard.hasOnlySourceWords(
          'Có sự cố bảo mật tài khoản cần kiểm tra.',
          src,
        ),
        isFalse,
      );
    },
  );

  test('câu chỉ dùng từ có trong nguồn thì đạt', () {
    const src = 'Đơn hàng đã được xác nhận, giao dự kiến ngày 20/12.';
    expect(
      LlmGuard.hasOnlySourceWords('Đơn hàng đã được xác nhận.', src),
      isTrue,
    );
  });
}
