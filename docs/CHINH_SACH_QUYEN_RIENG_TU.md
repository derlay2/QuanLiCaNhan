# Chính sách quyền riêng tư (bản nháp)

Ứng dụng Quản lý cá nhân lưu công việc, chi tiêu và một số thông tin sức khỏe do người dùng nhập. Tài liệu này mô tả dữ liệu nào được lưu, lưu ở đâu và được dùng như thế nào. Mọi mô tả đều dựa trên mã nguồn hiện tại.

> Bản nháp để báo cáo và kiểm tra. Trước khi đưa lên cửa hàng ứng dụng cần được người có thẩm quyền xem lại.

## 1. Dữ liệu được lưu

| Dữ liệu | Nơi lưu | Ghi chú |
|---|---|---|
| Công việc: tiêu đề, hạn, ưu tiên, ghi chú, tệp đính kèm | Trên máy (Hive, mã hóa) | Nếu đăng nhập, được đồng bộ lên Firebase Firestore |
| Chi tiêu và ngân sách tháng | Trên máy | Không gửi lên máy chủ trừ khi đồng bộ theo tài khoản |
| Hồ sơ sức khỏe (chiều cao, cân nặng, tuổi, mục tiêu) | Trên máy (mã hóa) | Chỉ dùng để gợi ý tập luyện trên máy |
| Thông báo Gmail (tiêu đề, dòng xem trước) | Trên máy | Tối đa 500 thông báo, giữ tối đa 30 ngày |
| Tài khoản đăng nhập (email, mã người dùng) | Firebase Authentication | Chỉ khi người dùng chọn đăng nhập |

## 2. Quyền đọc thông báo Gmail

- Ứng dụng chỉ đọc thông báo của ứng dụng Gmail (`com.google.android.gm`).
- Ứng dụng không đọc toàn bộ email. Chỉ lưu tiêu đề và đoạn xem trước mà Gmail đưa vào thông báo.
- Thông báo được lưu trong bộ nhớ riêng của ứng dụng trên máy và không gửi lên máy chủ.
- Người dùng có thể xóa toàn bộ dữ liệu Gmail đã lưu bằng nút xóa trong màn trợ lý. Việc này không thu hồi quyền Notification access; muốn thu hồi, vào cài đặt hệ thống của Android.
- Quyền này là tùy chọn. Nếu không cấp, các tính năng khác vẫn hoạt động.

## 3. Trợ lý trên máy

- Phân tích thói quen và tóm tắt Gmail được thực hiện trên máy.
- Mô hình ngôn ngữ chạy cục bộ. Khi tải mô hình lần đầu, ứng dụng tải tệp từ mạng; sau đó không gửi nội dung người dùng ra ngoài.
- Có thể tắt gợi ý thông minh trong Cài đặt.

## 4. Khóa ứng dụng

- Tính năng này tắt mặc định.
- Khi bật, ứng dụng yêu cầu vân tay hoặc mã khóa của máy mỗi khi mở lại.
- Ứng dụng không lưu vân tay hay mã khóa. Việc xác thực do hệ điều hành Android thực hiện.

## 5. Quyền trên thiết bị

| Quyền | Mục đích |
|---|---|
| Thông báo | Nhắc hạn chót và báo thức |
| Báo thức chính xác | Nhắc đúng giờ |
| Toàn màn hình (báo thức) | Hiện màn hình báo thức khi công việc ưu tiên cao đến hạn |
| Khởi động cùng máy | Đặt lại nhắc việc sau khi khởi động lại máy |
| Vân tay / sinh trắc học | Khóa ứng dụng, khi người dùng bật |
| Quyền đọc thông báo | Tùy chọn, để đọc thông báo Gmail |
| Micrô | Nhập công việc bằng giọng nói |

## 6. Người dùng có thể làm gì

- Xóa dữ liệu thông báo Gmail trong màn trợ lý.
- Xuất công việc ra tệp lịch (.ics) để sao lưu hoặc chuyển sang ứng dụng khác.
- Dùng ứng dụng không cần tài khoản: dữ liệu chỉ ở trên máy và không được đồng bộ lên Firebase.
- Gỡ ứng dụng, dữ liệu trên máy sẽ bị xóa theo.

## 7. Liên hệ

[Điền địa chỉ liên hệ của nhà phát triển trước khi công bố.]
