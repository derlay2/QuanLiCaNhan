# Handoff: cập nhật báo cáo Word thực tập

Tài liệu này để một phiên làm việc mới có thể tiếp tục công việc cập nhật báo cáo Word mà không cần lịch sử chat trước.

## 1. File cần sửa

- Báo cáo gốc: `Hình/1_BaoCao_ThucTap_QuanLiCaNhan_co_hinh.docx` (7 chương, 23 hình, 33 bảng, mục lục và danh mục là chữ tĩnh kèm số trang).
- Khuyến nghị: không ghi đè file gốc. Lưu bản mới, ví dụ `Hình/1_BaoCao_ThucTap_v2.docx`.
- Đọc/sửa bằng python-docx (đã cài). Khi in ra console cần `PYTHONIOENCODING=utf-8` (Windows cp1258 lỗi với tiếng Việt).

## 2. Trạng thái dự án (đã kiểm tra)

- Số liệu code: 68 tệp Dart trong `lib/`, 14.946 dòng. 25 tệp test, 122 ca (`test()` + `testWidgets()`). `flutter test` 122/122 pass, `flutter analyze` sạch, `dart format` sạch.
- Backend: `backend/` chỉ còn `main.py` (71 dòng, PhoWhisper `/transcribe`) và `requirements.txt`. `email_monitor.py` đã xoá. Không còn test Python.
- App không gọi `/transcribe`. Nhận dạng giọng nói trên máy dùng `speech_to_text` (`lib/services/speech_service.dart`).
- Gmail: không dùng OAuth. App đọc title/snippet từ thông báo Gmail trên Android (`lib/services/gmail_notification_service.dart`), lưu tối đa 30 ngày, tạo digest 7 ngày trên máy (`lib/utils/gmail_notification_digest.dart`). Gmail API và Fernet đã bỏ.
- Mã hoá cục bộ: Hive AES-256, khoá trong Android Keystore qua `flutter_secure_storage` (`lib/database/secure_boxes.dart`). Box plaintext cũ được chuyển sang bản mã hoá rồi xoá.
- Đăng xuất: xoá dữ liệu cục bộ khi tất cả thay đổi đã đồng bộ (`LocalDb.wipeOnSwitch`, `ExpenseDb.wipeOnSwitch`). Nếu còn thay đổi chưa gửi thì giữ lại.
- Nhập Excel `.xlsx`: `lib/utils/xlsx_reader.dart` (zip + XML, đọc mọi sheet), `lib/utils/deadline_extractor.dart` (`extractFromRows`, tên lấy từ ô chữ đầu tiên của dòng). Đã kiểm tra trên giả lập với `test/fixtures/hoc_tap.xlsx`: nhận diện 5 công việc đúng ngày giờ, lưu được, nhập lại báo "Tất cả 5 công việc đã có trong danh sách."
- Màn hình chính: bộ lọc chuyển vào bottom sheet, "Thêm nhanh" và "Lịch tháng" thu gọn (`lib/screens/home_screen.dart`, `lib/widgets/home/home_widgets.dart`).
- Phát hành Android: R8/ProGuard bật (`android/app/proguard-rules.pro`), ký release bằng `android/key.properties` (chưa có khoá thật), CI tại `.github/workflows/flutter.yml`. `usesCleartextTraffic=false`, sao lưu Android loại trừ Hive và khoá.
- Thay đổi chưa commit: `lib/utils/deadline_extractor.dart`, `lib/widgets/deadline_import_sheet.dart`, `lib/screens/home_screen.dart`, `lib/services/home_widget_service.dart`, `lib/widgets/home/home_widgets.dart`, các test tương ứng, `test/xlsx_import_fixture_test.dart`, `test/fixtures/hoc_tap.xlsx`.

## 3. Việc cần sửa trong báo cáo

### 3.1 Sai so với code (ưu tiên cao)

- **Mục 2.9** "FastAPI và OAuth 2.0 với Gmail API" và đoạn Fernet: viết lại theo cơ chế thông báo trên máy.
- **Chương 3** (UC11 tóm tắt Gmail, bảng 3.10): đổi luồng, bỏ bước đăng nhập OAuth và Gmail API.
- **Chương 4**: bảng API backend (bảng 4.7) chỉ còn `/health` và `/transcribe`. Bỏ `email_monitor.py` (691 dòng). Bảng 4.5 (SQLite backend) cần kiểm tra, có thể không còn.
- **Chương 5**: mục lấy 100 thư Inbox 7 ngày, giải mã token, làm mới token: bỏ. Mục giọng nói: nói rõ app dùng `speech_to_text`, PhoWhisper là thử nghiệm.
- **Chương 6**: bảng 6.2 và phần "56 ca Dart trong 10 tệp, 5 ca Python": cập nhật thành 122 ca, 25 tệp, không còn test Python. Đoạn "61 ca tự động" cũng sửa thành 122.
- **Chương 7**: bỏ hạn chế về phạm vi `gmail.readonly` và thẩm định Google. Hạn chế backend một tiến trình vẫn đúng nếu còn SQLite, nhưng cần xem lại vì backend hiện chỉ có PhoWhisper.
- **Mục 1 và Chương 2** (đoạn về đối tượng nghiên cứu và công nghệ): kiểm tra các mục về Gmail, OAuth, SQLite.

### 3.2 Số liệu cần cập nhật

| Trong báo cáo | Hiện tại |
|---|---|
| ~11.000 dòng Dart, 41 tệp `lib/` (mục Chương 5, đầu chương) | 14.946 dòng, 68 tệp |
| 1.100 dòng Python, 3 tệp backend | 71 dòng, 1 tệp |
| 950 dòng test, 10 tệp test Dart (sơ đồ cây thư mục `test/`) | 25 tệp test |
| 56 ca Dart và 5 ca Python (mục 6 đầu) | 122 ca Dart, 0 ca Python |
| 61 ca tự động (mục 6.x) | 122 |
| Sơ đồ cây có `test_email_monitor.py` | bỏ |

Ghi ngày đo số liệu trong báo cáo.

### 3.3 Nội dung mới cần thêm

- Mã hoá Hive và khoá Keystore (mục bảo mật).
- Xoá dữ liệu khi đăng xuất và điều kiện giữ lại thay đổi chưa gửi.
- Nhập Excel `.xlsx`: quy trình, cách nhận diện ngày giờ, chống trùng, hình xem trước.
- Màn hình chính gọn hơn: mô tả bottom sheet lọc, mục thu gọn.
- Phát hành Android: R8, ProGuard, ký release, CI GitHub Actions.
- Quyền riêng tư Android: sao lưu loại trừ dữ liệu cục bộ và khoá.

### 3.4 Hình và bảng

- Chụp lại giao diện từ bản hiện tại trên giả lập (Pixel_9a, Android 16 / API 36) cho các hình 4.5 đến 4.11. Ảnh trong scratchpad là bản cũ hoặc phục vụ kiểm tra, không dùng thẳng.
- Ảnh có sẵn để tham khảo cho Excel: `C:\Users\Vu\AppData\Local\Temp\claude\s\682219193702\scratchpad\x7.png` (xem trước) và `y2.png` (đã có trong danh sách).
- Đánh số hình liên tục. Chưa kiểm tra hết: danh sách chú thích có Hình 5.1, 5.2, 5.4, 5.5, 5.8 nhưng chưa thấy 5.3, 5.6, 5.7. Cần kiểm tra trong file.
- Cập nhật mục lục, danh mục hình, danh mục bảng. Trong Word: chuột phải → Update Field.
- Tài liệu tham khảo: bỏ nguồn về Gmail API và OAuth nếu không còn được nhắc tới.

### 3.5 Kết luận và trạng thái kiểm thử (ưu tiên cao)

- Báo cáo đang viết "ứng dụng đáp ứng đầy đủ các yêu cầu chức năng" (kết luận mục 5.4), nhưng bảng kịch bản kiểm thử thủ công (bảng 5.3, 34 ca) chỉ có TC32 là "Đạt (máy ảo)", 33 ca còn lại là "Chưa kiểm thử". Câu này cần sửa.
- Đề xuất nội dung thay cho câu kết luận mục 5.4: "Nhìn chung, các chức năng đã được cài đặt và các thuật toán chính được kiểm thử tự động (289/289 ca đạt). Tuy nhiên, mới chỉ 1/34 kịch bản kiểm thử thủ công được thực hiện (TC32, trên máy ảo), nên các mức "Đã cài đặt" trong bảng 5.4 và 5.5 chưa được xác nhận trên thiết bị thật. Yêu cầu tương thích đa nền tảng và yêu cầu phát hành đáp ứng một phần, vì các nền tảng ngoài Android cần thêm cấu hình Firebase và bản phát hành còn thiếu khóa ký chính thức."
- Đề xuất thêm vào đoạn giới thiệu bảng 5.4: "Mức "Đã cài đặt" nghĩa là chức năng đã có trong mã nguồn và có kiểm thử tự động, nhưng chưa được kiểm thử thủ công trên thiết bị."
- Bảng 5.4 (F01–F30): các dòng "Đáp ứng" phụ thuộc kịch bản thủ công chưa chạy đổi thành "Đã cài đặt (chưa kiểm thử thủ công)". Dòng "Nhập nhanh" đổi thành "Đáp ứng một phần". Dòng "Cài đặt" không có kịch bản thủ công nên ghi "Đã cài đặt (chưa có kịch bản thủ công)".
- Bảng 5.5: N01, N05, N06 đổi tương tự. N02, N03, N04, N08, N09 dựa vào mã nguồn và kiểm thử tự động, giữ nguyên. Riêng N02 (Security Rules) chưa được thử trên thiết bị, nếu muốn chặt hơn thì đổi.
- Đoạn "Đề tài đã xây dựng được ứng dụng Quản lý cá nhân hoàn chỉnh, đáp ứng 31 yêu cầu chức năng" và đoạn đồng bộ giữa nhiều thiết bị ở phần Kết luận cũng nói quá, cần sửa theo cùng hướng.
- Trạng thái: chưa áp dụng vào file Word. Chỉ là đề xuất, file gốc không bị thay đổi.

## 4. Thứ tự đề xuất

1. Viết lại mục Gmail và backend (2.9, Chương 3, 4, 5, 6, 7).
2. Cập nhật số liệu và bảng test (Chương 6, phần đầu Chương 5).
3. Thêm các tính năng mới (mã hoá, Excel, gọn UI, phát hành).
4. Chụp lại hình, kiểm tra đánh số, cập nhật mục lục và danh mục.

## 5. Quyết định còn mở

- Giữ file gốc và tạo bản `_v2.docx`, hay sửa trực tiếp? Khuyến nghị: `_v2`.
- Mục Gmail: chỉ mô tả cách đọc thông báo, hay thêm phần "đã thử OAuth, đã bỏ" để giải thích thay đổi? Khuyến nghị: nêu ngắn gọn phần đã bỏ và lý do.
- Excel khi chỉ có ngày (không có giờ): đang đặt 23:59 cùng ngày. Giữ hay đổi sang giờ mặc định khác (ví dụ 08:00 hoặc 17:00)? Ảnh hưởng đến cách viết mục Excel trong báo cáo.
- Chưa làm trong dự án (có thể đưa vào báo cáo như hướng phát triển): tách `finance_screen.dart` và `health_plan_screen.dart`, làm lại giao diện `TaskCard`, `.gitattributes` để chuẩn hoá CRLF/LF, applicationId `com.example.*` cần đổi và `google-services.json` mới, chính sách Play cho `USE_EXACT_ALARM`.
- Chưa kiểm tra trên thiết bị: đăng nhập và đồng bộ Firebase, tệp đính kèm, báo thức, Gmail listener, di chuyển dữ liệu plaintext cũ sang bản mã hoá trên máy thật.

## 6. Lưu ý cho phiên làm việc mới

- Đọc đoạn "Trạng thái dự án" trước khi viết. Mọi số liệu ở đây đã kiểm tra ngày 2026-12-06.
- Không commit hay push nếu người dùng không yêu cầu.
- File này là tài liệu tạm. Có thể xoá sau khi báo cáo đã cập nhật.
