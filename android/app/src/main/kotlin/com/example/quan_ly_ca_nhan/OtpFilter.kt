package com.example.quan_ly_ca_nhan

import java.text.Normalizer

/// Nhận ra thông báo chứa mã dùng một lần (OTP) để không lưu lại. Khi phân vân
/// thì coi là OTP: bỏ sót một tin bình thường ít hại hơn lưu một mã đăng nhập.
object OtpFilter {
    private val MARKS = Regex("\\p{M}+")

    private val KEYWORD = Regex(
        "\\b(?:otp|2fa|passcode|one[- ]time" +
            "|ma (?:xac (?:thuc|nhan|minh)|dang nhap|bao mat|kich hoat|pin)" +
            "|mat khau (?:dung )?(?:mot|1) lan" +
            "|(?:verification|security|confirmation|login|log-in|sign-?in|access|authentication) (?:code|pin)" +
            "|your (?:[\\w-]+ ){0,3}code|code (?:is|to)|code:? ?(?=\\d))\\b",
    )

    /// 4 đến 8 chữ số, có thể tách bằng dấu cách hoặc gạch. Không tính số tiền
    /// (10.000), ngày (25/12/2026), giờ (10:30) và số điện thoại.
    private val DIGITS = Regex(
        "(?<![\\d.,/:])(?<!\\d[ -])\\d(?:[ -]?\\d){3,7}(?![ -]?\\d)(?![.,/:]\\d)",
    )

    /// Mã lẫn chữ và số đứng ngay sau từ khóa: "ma xac thuc: a1b2c3".
    private val MIXED = Regex(
        "\\b(?:otp|code|ma [a-z ]{3,12})(?: cua ban)?(?: la| is)?[: ]+(?=[a-z]*\\d)(?=\\d*[a-z])[a-z0-9]{4,8}\\b",
    )

    fun isOtp(title: String, body: String): Boolean {
        val text = fold("$title\n$body")
        return KEYWORD.containsMatchIn(text) &&
            (DIGITS.containsMatchIn(text) || MIXED.containsMatchIn(text))
    }

    private fun fold(text: String): String =
        Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD)
            .replace(MARKS, "")
            .replace('đ', 'd')
}
