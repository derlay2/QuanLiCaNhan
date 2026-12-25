# Chính sách quyền riêng tư (bản nháp)

Ứng dụng Quản lý cá nhân lưu công việc, chi tiêu và một số thông tin sức khỏe do người dùng nhập. Tài liệu này mô tả dữ liệu nào được lưu, lưu ở đâu và được dùng như thế nào. Mọi mô tả đều dựa trên mã nguồn hiện tại.

> Bản nháp để báo cáo và kiểm tra. Trước khi đưa lên cửa hàng ứng dụng cần được người có thẩm quyền xem lại.

## 1. Dữ liệu được lưu

| Dữ liệu | Nơi lưu | Ghi chú |
|---|---|---|
| Công việc: tiêu đề, hạn, ưu tiên, ghi chú, tệp đính kèm | Trên máy (Hive, mã hóa) | Nếu đăng nhập, được đồng bộ lên Firebase Firestore |
| Chi tiêu | Trên máy (Hive, mã hóa) | Nếu đăng nhập, được đồng bộ lên Firebase Firestore |
| Câu nói với trợ lý và tên việc mà người dùng đã sửa hoặc xác nhận, để app tự học | Trên máy (Hive, mã hóa), tách theo tài khoản, tối đa 200 câu mỗi loại | Không đồng bộ, không có trong tệp sao lưu; đăng xuất không xóa. Xem và xóa ở Cài đặt, mục "App đã học gì về bạn" |
| Ngân sách tháng và thói quen | Trên máy (Hive, mã hóa) | Không đồng bộ; đăng xuất không xóa, chỉ đóng lại theo tài khoản |
| Tệp đính kèm | Trên máy, trong thư mục riêng của ứng dụng, không mã hóa thêm | Nếu đăng nhập, được tải lên Firebase Storage |
| Tệp sao lưu (.json) do người dùng tự xuất | Nơi người dùng chọn, **không mã hóa** | Có công việc, chi tiêu, ngân sách, hồ sơ sức khỏe và thói quen |
| Hồ sơ sức khỏe (chiều cao, cân nặng, tuổi, mục tiêu) | Trên máy (mã hóa) | Chỉ dùng để gợi ý tập luyện trên máy; không đồng bộ |
| Thông báo lấy khi người dùng bấm quét (tiêu đề, nội dung hiện trên thông báo) | Trên máy (mã hóa AES-256, khóa trong Android Keystore) | Tối đa 500 thông báo, giữ tối đa 30 ngày, xóa khi đăng xuất |
| Tài khoản đăng nhập (email, mã người dùng) | Firebase Authentication | Chỉ khi người dùng chọn đăng nhập |

## 2. Quyền đọc thông báo

- Ứng dụng chỉ đọc thông báo khi người dùng bấm nút quét. Thông báo mới đến không tự được lưu.
- Mỗi lần quét lấy mọi thông báo đang hiện trên thanh thông báo, của tất cả ứng dụng. Thông báo đã gạt đi trước đó không lấy lại được.
- Thông báo trông giống mã OTP được bỏ qua, không lưu. Bộ lọc dựa trên từ khóa nên có thể bỏ sót.
- Ứng dụng không đọc toàn bộ email hay tin nhắn. Chỉ lưu tiêu đề và nội dung hiện trên thông báo.
- Thông báo được lưu trong bộ nhớ riêng của ứng dụng trên máy và không gửi lên máy chủ.
- Người dùng có thể xóa toàn bộ thông báo đã lưu bằng nút xóa trong màn trợ lý. Việc này không thu hồi quyền Notification access; muốn thu hồi, vào cài đặt hệ thống của Android.
- Quyền này là tùy chọn. Nếu không cấp, các tính năng khác vẫn hoạt động.

## 3. Trợ lý trên máy

- Phân tích thói quen và tóm tắt Gmail được thực hiện trên máy.
- Mô hình ngôn ngữ chạy cục bộ. Khi cần mô hình lần đầu, ứng dụng hỏi trước rồi mới tải tệp khoảng 1,1 GB từ mạng và kiểm tra SHA-256; sau đó không gửi nội dung người dùng ra ngoài.
- Có thể tắt gợi ý thông minh trong Cài đặt.

## 4. Khóa ứng dụng

- Tính năng này tắt mặc định.
- Khi bật, ứng dụng yêu cầu vân tay hoặc mã khóa của máy mỗi khi mở lại. Widget chỉ hiện số việc; thông báo được đánh dấu riêng tư để Android ẩn nội dung trên màn hình khóa theo cài đặt của máy.
- Ứng dụng không lưu vân tay hay mã khóa. Việc xác thực do hệ điều hành Android thực hiện.

## 5. Quyền trên thiết bị

| Quyền | Mục đích |
|---|---|
| Thông báo | Nhắc hạn chót và báo thức |
| Báo thức chính xác | Nhắc đúng giờ |
| Toàn màn hình (báo thức) | Hiện màn hình báo thức khi công việc ưu tiên cao đến hạn |
| Khởi động cùng máy | Đặt lại nhắc việc sau khi khởi động lại máy |
| Vân tay / sinh trắc học | Khóa ứng dụng, khi người dùng bật |
| Quyền đọc thông báo | Tùy chọn, để quét thanh thông báo khi người dùng bấm nút |
| Micrô | Nhập công việc bằng giọng nói. Việc nhận dạng do dịch vụ giọng nói của máy thực hiện, âm thanh có thể được gửi tới nhà cung cấp dịch vụ đó (thường là Google) |

## 6. Người dùng có thể làm gì

- Xóa thông báo đã lưu trong màn trợ lý.
- Sao lưu và khôi phục dữ liệu bằng tệp .json trong Cài đặt.
- Xuất công việc ra tệp lịch (.ics) để sao lưu hoặc chuyển sang ứng dụng khác.
- Dùng ứng dụng không cần tài khoản: dữ liệu chỉ ở trên máy và không được đồng bộ lên Firebase.
- Gỡ ứng dụng, dữ liệu trên máy sẽ bị xóa theo.

## 7. Liên hệ

[Điền địa chỉ liên hệ của nhà phát triển trước khi công bố.]
