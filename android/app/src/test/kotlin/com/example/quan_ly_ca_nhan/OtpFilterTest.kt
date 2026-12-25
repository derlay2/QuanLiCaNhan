package com.example.quan_ly_ca_nhan

import org.junit.Assert.assertEquals
import org.junit.Test

class OtpFilterTest {
    @Test
    fun skipsOneTimeCodes() {
        for (text in listOf(
            "Mã OTP của bạn là 482913. Không chia sẻ cho ai.",
            "Ma xac thuc: 1234, hieu luc 5 phut",
            "Mã xác nhận đăng nhập của bạn là 55 21 90",
            "G-482913 is your Google verification code.",
            "WhatsApp code: 123-456",
            "Your Zalo login code is 4829",
            "Mật khẩu một lần 90817263",
            "Mã xác thực: A1B2C3",
        )) {
            assertEquals(text, true, OtpFilter.isOtp("Tin nhắn", text))
        }
        assertEquals(true, OtpFilter.isOtp("Mã đăng nhập", "837261"))
    }

    @Test
    fun keepsOrdinaryNotifications() {
        for (text in listOf(
            "Họp nhóm lúc 10:30 ngày 25/12/2026",
            "TK 1234 vừa chi 1.250.000 đ tại siêu thị",
            "Mã giao dịch 12345678, số tiền 50.000 đ",
            "Nộp báo cáo trước ngày 28/12",
            "Anh ơi gọi em số 0901 234 567 nhé",
            "Không chia sẻ mã OTP cho bất kỳ ai",
            "Mã xác nhận sẽ được gửi trước 10:30 ngày 25/12/2026",
            "Đơn hàng 583920 đang giao",
        )) {
            assertEquals(text, false, OtpFilter.isOtp("Thông báo", text))
        }
    }
}
