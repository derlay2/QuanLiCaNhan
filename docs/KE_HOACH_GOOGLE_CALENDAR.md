# Kế hoạch tích hợp Google Calendar API

Trạng thái: **đề xuất, chưa triển khai**. Mục tiêu: đẩy công việc có hạn chót lên Google Calendar của người dùng, một chiều (app → Google) trước.

## 1. Phạm vi

**Làm trong giai đoạn đầu**
- Tùy chọn "Đồng bộ Google Calendar" trong Cài đặt, mặc định tắt.
- Khi bật: công việc có hạn chót được tạo thành sự kiện trên lịch chính của tài khoản đang đăng nhập.
- Tạo, sửa (đổi tên, đổi hạn), xóa và đánh dấu hoàn thành đều phản ánh lên sự kiện tương ứng.
- Kéo thả công việc vào ô ngày (đã có) cũng tạo sự kiện mới.

**Không làm lúc này**
- Hai chiều: đọc sự kiện từ Google về app.
- Nhiều lịch: chỉ dùng lịch chính (`primary`).
- Gmail API: tách riêng, xem tài liệu lịch/email trước đó.

## 2. Cấu hình Google Cloud (làm thủ công, một lần)

1. Bật **Google Calendar API** trong cùng project đang dùng cho đăng nhập Google.
2. Cấu hình **OAuth consent screen**: tên app, email hỗ trợ, chính sách quyền riêng tư (dùng `docs/CHINH_SACH_QUYEN_RIENG_TU.md` đã cập nhật).
3. Chọn scope. Ưu tiên scope hẹp nhất có thể:
   - `https://www.googleapis.com/auth/calendar.events` là scope phổ biến, đủ để tạo/sửa/xóa sự kiện.
   - Kiểm tra xem scope hẹp hơn (ví dụ chỉ quản lý sự kiện do app tạo) có sẵn không, vì scope càng hẹp càng ít bị yêu cầu xét duyệt.
4. Khi app còn thử nghiệm, thêm tài khoản thử nghiệm vào danh sách. Để phát hành công khai, cần xét duyệt OAuth.
5. Client Android đã có SHA-1 từ đăng nhập Google hiện tại, nên thường không cần tạo thêm.

## 3. Xác thực trong app

- Dùng `google_sign_in` (đang ở phiên bản ^7.2.0). Khi cần quyền lịch, yêu cầu scope qua `authorizationClient` và nhận access token.
- Không yêu cầu scope lịch ngay khi đăng nhập. Chỉ hỏi khi người dùng bật tùy chọn đồng bộ.
- Nếu người dùng từ chối quyền, giữ tùy chọn tắt và hiện thông báo giải thích.
- Đăng xuất hoặc tắt tùy chọn: xóa trạng thái đồng bộ cục bộ. Có hỏi có xóa các sự kiện đã tạo trên Google không.
- Chế độ khách (`SettingsService.setGuestMode`) không có tài khoản nên không dùng được tính năng này.

## 4. Thay đổi dữ liệu

- `TaskModel` thêm trường `googleEventId` (nullable). Trường này là khóa để sửa/xóa đúng sự kiện đã tạo.
- `TaskModel` đang lưu bằng Hive (mã hóa). Thêm trường cần cập nhật adapter và xử lý dữ liệu cũ (mặc định `null`).
- Hàng đợi thao tác chờ mạng: một hộp Hive riêng lưu các thao tác `create/update/delete` chưa gửi được, thử lại khi có mạng và khi app mở.

## 5. Module mới

`lib/services/google_calendar_service.dart`:
- Nhận một HTTP client có header xác thực (dùng gói `googleapis` cho Calendar v3, hoặc tự gọi REST).
- Hàm chính: `upsertEvent(task)`, `deleteEvent(eventId)`, `markDone(task)`.
- Ánh xạ: `summary` = tên công việc; `start` = hạn chót; `end` = hạn + 30 phút; `description` = ghi chú và dòng "Tạo từ Quản lý cá nhân"; múi giờ `Asia/Ho_Chi_Minh` (hoặc múi giờ của máy).
- Nhắc nhở: dùng `reminders` của Google, không dùng thông báo cục bộ để tránh nhắc hai lần.
- Lỗi: phân loại thành mạng, hết hạn token, quyền bị thu hồi, và lỗi khác để báo đúng cho người dùng.

## 6. Móc vào luồng hiện có

| Sự kiện trong app | Hành động trên Google |
|---|---|
| Tạo công việc (form, giọng nói, ảnh/văn bản, trợ lý) | Tạo sự kiện, lưu `googleEventId` |
| Sửa tên/hạn | Cập nhật sự kiện |
| Xóa công việc | Xóa sự kiện |
| Đánh dấu hoàn thành | Đổi trạng thái (ví dụ thêm tiền tố vào tên hoặc đổi màu) |
| Kéo thả vào lịch (bản sao) | Tạo sự kiện cho bản sao |

Điểm chạm: `LocalDb.createTask`, `LocalDb.toggleCompleted`, `LocalDb.deleteTask`, và các màn hình sửa công việc. Nên đặt đồng bộ ở lớp `LocalDb` hoặc một lớp bao quanh, không rải trong từng màn hình.

## 7. Quyền riêng tư và đồng ý

- Tùy chọn có mô tả rõ: dữ liệu nào được gửi (tên và hạn công việc, ghi chú nếu bật), gửi đến đâu (tài khoản Google của chính người dùng), và cách tắt.
- Cập nhật `docs/CHINH_SACH_QUYEN_RIENG_TU.md`: liệt kê dữ liệu gửi sang Google Calendar.
- Không gửi email của người dùng sang bất kỳ dịch vụ nào ngoài nhu cầu xác thực.
- Không đưa dữ liệu công việc vào log.

## 8. Kiểm thử

- **Unit test:** ánh xạ `TaskModel` → sự kiện; hàng đợi thao tác (thêm, thử lại, bỏ khi thành công); phân loại lỗi. Dùng HTTP client giả.
- **Widget test:** công tắc đồng bộ bật/tắt đúng trạng thái; thông báo khi từ chối quyền.
- **Thủ công trên máy ảo:** dùng một tài khoản Google thử nghiệm do bạn sở hữu (không dùng tài khoản chính nếu chưa hỏi). Kiểm tra tạo/sửa/xóa/hoàn thành, và tình huống mất mạng rồi có lại.
- Chạy `flutter test` và `flutter analyze` trước khi commit.

## 9. Rủi ro

- **Xét duyệt OAuth** có thể mất thời gian và yêu cầu chính sách quyền riêng tư đầy đủ. Đây là rủi ro lớn nhất nếu muốn phát hành công khai.
- **Lệch dữ liệu:** sự kiện bị sửa trực tiếp trên Google sẽ không tự về app trong giai đoạn một chiều. Cần ghi rõ cho người dùng.
- **Giới hạn tốc độ (quota)** của API: khi nhập hàng loạt (Excel, ảnh) có nhiều công việc, cần gửi tuần tự hoặc theo lô nhỏ.
- **Hive và dữ liệu cũ:** đổi cấu trúc `TaskModel` phải kiểm tra bản cài đặt đã có dữ liệu.

## 10. Thứ tự thực hiện đề xuất

1. Cấu hình Google Cloud và scope (mục 2), thêm tài khoản thử nghiệm.
2. Thêm trường `googleEventId`, cập nhật adapter Hive, kiểm tra dữ liệu cũ.
3. Viết `GoogleCalendarService` và test với HTTP client giả.
4. Hàng đợi thao tác chờ mạng.
5. Công tắc trong Cài đặt, luồng xin quyền, thông báo lỗi.
6. Móc vào các điểm tạo/sửa/xóa/hoàn thành (mục 6).
7. Cập nhật chính sách quyền riêng tư.
8. Kiểm thử thủ công trên máy ảo với tài khoản thử nghiệm.

## 11. Câu hỏi cần quyết định

- Đồng bộ một chiều (app → Google) có đủ cho giai đoạn đầu không?
- Có đồng bộ mọi công việc có hạn chót, hay chỉ những công việc người dùng chọn?
- Khi đánh dấu hoàn thành trong app, muốn xóa sự kiện hay đổi trạng thái trên Google?
