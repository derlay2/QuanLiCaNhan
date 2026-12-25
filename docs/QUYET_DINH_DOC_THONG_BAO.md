# Quyết định: giữ tính năng đọc thông báo (Gmail, Zalo, Messenger)

## Quyết định

Giữ tính năng dùng `NotificationListenerService`, nhưng chỉ đọc khi người dùng bấm nút quét (đổi ngày 25/12/2026). Mỗi lần quét lấy thông báo đang hiện của mọi ứng dụng, không ghi ngầm.

## Lý do

- Tính năng là phần cốt lõi của trợ lý tóm tắt, và toàn bộ xử lý chạy trên máy.
- Không có mã nào gửi dữ liệu thông báo ra ngoài (đã kiểm tra `GmailNotificationListener.kt`, không có kết nối mạng).

## Cam kết đã triển khai trong code

- Không có `onNotificationPosted`: thông báo mới đến không tự được lưu.
- Bỏ qua thông báo trông giống mã OTP (`OtpFilter.kt`, có test).
- Mã hóa bằng AES-256-GCM, khóa nằm trong Android Keystore (`EncryptedText.kt`). Bản cũ lưu chữ thường được mã hóa lại ở lần đọc đầu tiên.
- Lưu tối đa 500 bản ghi, tự xóa sau 30 ngày, mỗi trường tối đa 5000 ký tự.
- Trước khi mở cài đặt quyền, hiện hộp thoại giải thích việc đọc, nơi lưu và cách thu hồi (`lib/widgets/email_summary_panel.dart`).
- Nút "Xóa thông báo đã lưu" xóa dữ liệu trên máy.

## Việc còn lại trước khi phát hành

- Đối chiếu lại chính sách Google Play về quyền truy cập thông báo, vì chính sách có thể thay đổi. Chuẩn bị giải trình nếu được hỏi.
