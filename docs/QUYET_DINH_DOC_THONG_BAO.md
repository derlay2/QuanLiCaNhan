# Quyết định: giữ tính năng đọc thông báo (Gmail, Zalo, Messenger)

## Quyết định

Giữ tính năng dùng `NotificationListenerService` để đọc thông báo từ các ứng dụng người dùng chọn. Mặc định chỉ bật Gmail.

## Lý do

- Tính năng là phần cốt lõi của trợ lý tóm tắt, và toàn bộ xử lý chạy trên máy.
- Không có mã nào gửi dữ liệu thông báo ra ngoài (đã kiểm tra `GmailNotificationListener.kt`, không có kết nối mạng).

## Cam kết đã triển khai trong code

- Chỉ đọc các gói người dùng bật trong danh sách theo dõi (mặc định `com.google.android.gm`).
- Lưu tối đa 500 bản ghi, tự xóa sau 30 ngày, mỗi trường tối đa 5000 ký tự.
- Trước khi mở cài đặt quyền, hiện hộp thoại giải thích việc đọc, nơi lưu và cách thu hồi (`lib/widgets/email_summary_panel.dart`).
- Nút "Xóa thông báo đã lưu" xóa dữ liệu trên máy.

## Việc còn lại trước khi phát hành

- Đối chiếu lại chính sách Google Play về quyền truy cập thông báo, vì chính sách có thể thay đổi. Chuẩn bị giải trình nếu được hỏi.
- Cập nhật `docs/CHINH_SACH_QUYEN_RIENG_TU.md` cho khớp với hành vi trên.
