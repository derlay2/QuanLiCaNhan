# Số liệu đo lường

Tài liệu này chỉ ghi số liệu đã đo trên máy phát triển và máy ảo. Mỗi số có
cách đo và số lần đo kèm theo, để trả lời khi hội đồng hỏi.

## Môi trường đo

| Thành phần | Thông tin |
| --- | --- |
| CPU | Intel Core i5-12450H, 12 luồng logic |
| RAM | 15,7 GB |
| Hệ điều hành | Windows 11 Home (10.0.26300) |
| Flutter / Dart | Flutter 3.47.9 (stable), Dart SDK `^3.12.0` |
| Máy ảo | AVD `Pixel_8_Pro` (emulator-5554), chạy trên host Windows, bản **debug** |

Số liệu máy ảo chỉ mang tính tham khảo: máy ảo chạy ảo hóa, nên chậm hơn điện
thoại thật. Chưa có số đo trên điện thoại thật.

## 1. Thuật toán (thuần Dart, không cần máy ảo)

Nguồn: `benchmark/algorithm_benchmark_test.dart`. Dữ liệu sinh ngẫu nhiên với
seed cố định (`Random(42)`), mỗi phép đo có 2 lần khởi động và 15 lần đo.
Bảng dưới lấy **trung vị** của hai lần chạy ổn định (lần 2 và 3). Lần chạy đầu
chậm hơn rõ rệt do máy đang bận lúc khởi động nên không dùng làm kết quả chính.

| Phép đo | 100 việc | 1.000 việc | 5.000 việc |
| --- | --- | --- | --- |
| Học thói quen (`RoutineEngine.learn`) | 4,7–5,5 ms | 37,5 ms | 198 ms |
| Phát hiện trùng giờ (`RoutineEngine.conflicts`) | 1,9–2,3 ms | 20,5–21,2 ms | 113 ms |
| Tất cả gợi ý công việc (`HabitEngine.taskSuggestions`) | 6,8–7,9 ms | 60–61 ms | 318–321 ms |
| Kiểm tra từ khóa tóm tắt (`LlmGuard`), mỗi lần | 0,13–0,41 ms | | |

**Tối ưu đã thực hiện:** lần đo đầu, `conflicts` duyệt mọi cặp việc và mất
**1,77 s** với 5.000 việc (đo 1 lần, nhiều dao động). Sau khi thêm điều kiện
dừng sớm vì danh sách đã sắp theo giờ, còn **113 ms** (median 2 lần ổn định).
Kết quả trùng giờ không đổi: 6 test của `routine_engine_test.dart` vẫn pass.

**Dao động:** cùng một đoạn code, `learn` ở 5.000 việc đo được 202 ms, 697 ms
và 198 ms ở các lần chạy khác nhau. Số liệu có độ dao động lớn, nên nên báo
khoảng giá trị, không báo một số duy nhất.

## 2. Độ phủ test (`flutter test --coverage`)

Toàn bộ dự án: **232 test pass**, độ phủ dòng lệnh **66,3%** (2.305 / 3.478 dòng).

| File | Độ phủ dòng |
| --- | --- |
| `lib/ai/email_summarizer.dart` | 100,0% (53/53) |
| `lib/ai/habit_engine.dart` | 96,8% (243/251) |
| `lib/ai/llm_guard.dart` | 94,7% (36/38) |
| `lib/ai/routine_engine.dart` | 78,3% (112/143) |
| `lib/services/local_assistant_llm.dart` | Không có trong báo cáo: không test nào tải file này |

## 3. Khởi động ứng dụng (máy ảo, bản debug)

Đo bằng `adb shell am start -W`.

- **Khởi động nguội** (đã dừng hẳn app): 5.074 ms và 6.040 ms ở hai lần đo hợp lệ.
  Một lần khác hết thời gian chờ (10.806 ms) nên không tính.
- **Khởi động ấm** (app đang ở nền, bấm Home rồi mở lại): 588 ms, 685 ms và 620 ms.

Lần cài đặt đầu tiên trên máy ảo có log 23,8 s đến khi màn hình hiện. Đó là
thời gian khởi động đầu tiên sau khi cài, không đại diện cho lần mở thường.

## 4. Kích thước APK phát hành

- `QuanLiCaNhan-v1.0.0.apk`: **193.920.862 byte (≈ 194 MB)**, bản ký bằng khóa
  phát hành, gộp mọi kiến trúc CPU. Số liệu lấy từ GitHub Release.
- Chưa đo bản tách theo ABI. Dự kiến nhỏ hơn đáng kể nhưng chưa có số.

## 5. Tóm tắt thông báo Gmail bằng model trên máy (máy ảo)

Model: Qwen2.5 1.5B Instruct, lượng tử hóa Q4_K_M (chạy bằng llama.cpp qua
`flutter_edge_ai_llama`). Đo bằng log `[bench]` trong `email_summary_panel.dart`
(chỉ ghi khi chạy debug), cho 6 thông báo gần nhất.

| Thông báo | Thời gian | Kết quả |
| --- | --- | --- |
| 1 | 28,96 s | Giữ nguyên văn |
| 2 | 52,78 s | Giữ nguyên văn |
| 3 | 67,43 s | Giữ nguyên văn |
| 4 | 46,06 s | Giữ nguyên văn |
| 5 | 51,68 s | Giữ nguyên văn |
| 6 | 50,04 s | Giữ nguyên văn |

- Thời gian mỗi thông báo: **29–67 s**, trung vị khoảng **50 s**. Tổng 6 thông báo
  khoảng 5 phút.
- **Cả 6 thông báo đều không qua kiểm tra và hiện nguyên văn.** Đây là kết quả
  với bộ kiểm tra từ khóa hiện tại (`requireSourceWords: true`). Trước khi thêm
  kiểm tra này, model đã tạo được câu nhưng có câu bịa chủ đề, ví dụ "sự cố bảo
  mật" không có trong thông báo.
- Chưa xác định vì sao model không tạo câu đạt yêu cầu. Có thể do câu trả lời
  quá ngắn hoặc dùng từ không có trong nguồn. Chưa kiểm tra bằng cách ghi lại
  nội dung model trả về.

## 6. Gợi ý danh mục chi tiêu (thuần Dart)

Nguồn: `benchmark/category_benchmark_test.dart`. Chạy: `flutter test benchmark/category_benchmark_test.dart`.
Bộ dữ liệu: 120 ghi chú tiếng Việt do người phát triển viết tay, 8 danh mục chi, 15 ghi chú mỗi danh mục.
Đánh giá 5-fold chéo: mỗi lần học từ 96 ghi chú, kiểm tra trên 24 ghi chú.

| Cách đoán | Phủ (có trả lời) | Đúng khi trả lời | Đúng tổng thể |
| --- | --- | --- | --- |
| 1. Đa số | 100,0% | 12,5% | 12,5% |
| 2. Từ khóa cố định | 66,7% | 83,8% | 55,8% |
| 3. Naive Bayes đã học | 8,3% | 80,0% | 6,7% |
| 4. Đường thực tế của app (học trước, rồi từ khóa) | 66,7% | 83,8% | 55,8% |

**Cách đọc:** Đường thực tế của app cho kết quả đúng như từ khóa, vì Naive Bayes hầu như không trả lời.
Lý do: bộ dữ liệu này gần như mỗi ghi chú là một cụm từ riêng, nên hiếm khi có từ đã thấy trong lịch sử
(điều kiện `tokens.any(vocabulary.contains)`). Trong dùng thực tế, người dùng lặp lại tên quán và cụm từ
nhiều hơn, nên phủ của Naive Bayes sẽ cao hơn. Con số 8,3% là của bộ dữ liệu này, không phải của người dùng thật.

**Hạn chế:** bộ dữ liệu do người phát triển viết, không phải dữ liệu thật; số liệu chỉ cho thấy so sánh tương đối.

## 7. Độ liên quan của ngữ cảnh trợ lý (thuần Dart, 500 câu)

Nguồn: `benchmark/relevance_benchmark_test.dart`. Chạy: `flutter test benchmark/relevance_benchmark_test.dart`.
Đo phần code chọn việc đưa vào prompt (`ContextSelector.relevantTasks`) và cờ tài chính/sức khỏe.
Không đo câu trả lời của model trên máy: mỗi câu mất khoảng 50 giây trên điện thoại, nên không chạy 500 câu ở đây.

Bộ dữ liệu: 100 câu gốc do người phát triển viết, mỗi câu có đáp án tính bằng luật độc lập.
Mỗi câu có 5 kiểu viết: gốc có dấu, bỏ dấu, xóa một chữ, đảo hai chữ, viết hoa.
Danh sách việc cố định gồm 10 việc (9 việc chưa xong).

| Kiểu viết | Nhớ đủ việc cần thiết | Câu đủ hết | Câu không cần việc vẫn có việc | Cờ tài chính/sức khỏe đúng |
| --- | --- | --- | --- | --- |
| Gốc có dấu | 99,2% | 98,6% | 100% | 91,0% |
| Bỏ dấu | 99,2% | 98,6% | 100% | 91,0% |
| Xóa một chữ | 86,0% | 86,5% | 100% | 89,5% |
| Đảo hai chữ | 86,0% | 86,5% | 100% | 89,5% |
| Viết hoa | 99,2% | 98,6% | 100% | 91,0% |

Theo nhóm câu hỏi (gốc, chưa tính kiểu viết):

| Nhóm | Số câu | Nhớ đủ việc | Ghi chú |
| --- | --- | --- | --- |
| Nhắc tên việc | 270 | 97,8% | |
| Hôm nay | 25 | 100% | |
| Ngày mai | 25 | 88% | "mai có việc gì" bỏ sót "Ôn thi giữa kỳ" |
| Quá hạn | 25 | 100% | Một phần nhờ danh sách dự phòng, xem bên dưới |
| Tuần này | 25 | 88% | |
| Việc đã xong | 25 | - | Cờ sức khỏe đúng 50%: "nộp bài tập" làm bật cờ sức khỏe |
| Không cần việc | 55 | - | Luôn có việc đưa vào (danh sách dự phòng) |
| Tài chính | 25 | - | Cờ tài chính đúng 100% |
| Sức khỏe | 25 | - | Cờ sức khỏe đúng 78% |

**Cách đọc:**
- Khi không khớp việc nào, code đưa 5 việc ưu tiên vào prompt. Vì vậy câu không cần việc vẫn luôn có việc,
  và một phần điểm "nhớ đủ việc" của nhóm quá hạn và hôm nay là nhờ danh sách dự phòng, không phải do khớp đúng.
- Kiểu viết có lỗi chính tả (xóa một chữ, đảo hai chữ) làm tên việc không khớp, nên nhớ việc giảm còn 86%.
- Các câu gốc chỉ có một lỗi thật: "mai có việc gì" không được hiểu là ngày mai.

**Lỗi phát hiện được:**
1. "mai" một mình không được nhận là ngày mai, vì "mai" nằm trong danh sách từ bỏ qua.
2. "tập" trong "nộp bài tập" làm bật cờ sức khỏe, nên các câu về việc đã xong bị coi là hỏi về sức khỏe.
3. Câu "việc nào bị trễ" không khớp khung quá hạn, vì quy tắc chỉ nhận "trễ hạn" và "quá hạn".

**Hạn chế:** bộ dữ liệu do người phát triển viết và dùng cùng một danh sách việc.
Chưa đo câu trả lời của model trên máy.

## 8. Ngữ cảnh chi tiêu và sức khỏe (thuần Dart, 16 câu)

Nguồn: `benchmark/life_context_benchmark_test.dart`. Chạy: `flutter test benchmark/life_context_benchmark_test.dart`.
Đo việc ngữ cảnh gửi cho model có chứa số liệu cần thiết cho câu hỏi hay không: tháng này, tháng trước, hôm nay,
thu nhập, ngân sách còn lại, top 3 danh mục, BMI, buổi tập tuần này và lịch hôm nay.
Không đo câu trả lời của model. Kết quả: **16/16 câu đủ số liệu**.
Lưu ý: đáp án và dữ liệu mẫu do người phát triển viết, nên kết quả này chỉ cho biết ngữ cảnh đúng, không đo độ chính xác của model.

## Hạn chế cần nêu khi trình bày

1. Mọi số liệu đo trên một máy Windows và một máy ảo. Chưa đo trên điện thoại thật.
2. Dữ liệu thuật toán là dữ liệu sinh ngẫu nhiên, không phải dữ liệu thật của người dùng.
3. Độ dao động của máy đo khá lớn. Số liệu nên ghi dạng khoảng hoặc trung vị.
4. Tóm tắt bằng model hiện không tạo được kết quả hợp lệ trên 6 thông báo đo được.
   Nếu hội đồng hỏi về tính năng này, nên nói rõ tình trạng này thay vì trình bày
   như đã hoạt động tốt.

## Cách chạy lại

```powershell
flutter test benchmark/algorithm_benchmark_test.dart
```

```powershell
flutter test --coverage
```

```powershell
adb shell am start -W -n com.example.quan_ly_ca_nhan/.MainActivity
```
