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

Nguồn: `benchmark/category_benchmark_test.dart`. Đo ngày 25/12/2026.
Bộ dữ liệu: 120 ghi chú do người phát triển viết, 8 danh mục, 15 ghi chú mỗi danh mục. Naive Bayes được đánh giá
5-fold chéo. Mạng nơ-ron không học thêm từ 120 ghi chú này, nhưng 38 ghi chú trùng y nguyên với từ vựng huấn luyện
của nó, nên **cột cần dùng là 82 ghi chú không trùng**.

| Cách đoán | Đúng tổng thể, cả 120 | Phủ, 82 không trùng | Đúng khi trả lời, 82 | **Đúng tổng thể, 82** |
| --- | --- | --- | --- | --- |
| Đa số | 12,5% | 100,0% | 13,4% | 13,4% |
| Từ khóa cố định (cách cũ của app) | 55,8% | 63,4% | 82,7% | 52,4% |
| Naive Bayes đã học | 6,7% | 9,8% | 75,0% | 7,3% |
| Mạng nơ-ron | 82,5% | 85,4% | 90,0% | 76,8% |
| **App hiện nay:** đã học, mạng nơ-ron, rồi từ khóa | 85,0% | 89,0% | 90,4% | **80,5%** |

**Hạn chế:** từ vựng huấn luyện và 120 ghi chú đều do người phát triển viết, và thứ tự ghép được chọn trên chính bộ
này. Cần đo lại trên câu của người thật (xem `ml/README.md`) trước khi nói về độ chính xác khi sử dụng.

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

## 9. Mạng nơ-ron hiểu câu, cụm từ chưa gặp (Python)

Nguồn: `ml/huan_luyen.py`, kết quả ở `ml/ket_qua.json`. Giữ lại 20% cụm từ và mẫu câu, sinh 2.000 câu từ phần giữ
lại, có bỏ dấu và gõ sai. Lặp 5 lần với cách chia khác nhau; ghi trung bình (thấp nhất - cao nhất).

| Việc cần đoán | Naive Bayes | Mạng nơ-ron |
| --- | --- | --- |
| Ý định (7 loại) | 67,4% (60,3 - 70,5) | 67,2% (62,8 - 72,3) |
| Danh mục chi (8 loại) | 46,1% (41,4 - 52,4) | 48,4% (44,0 - 55,6) |
| Danh mục việc (4 loại) | 60,2% (54,0 - 67,9) | 65,9% (58,6 - 71,8) |

**Cách đọc:** đây là phép thử khó, vì cả cụm từ lẫn mẫu câu đều mới. Ở phần ý định, mạng nơ-ron **không hơn** Naive
Bayes. Dữ liệu tạm còn ít và do một nguồn viết; bước cải thiện tiếp theo là câu của người thật, không phải mạng lớn hơn.

## 10. Dự đoán trễ hạn và dự báo chi tiêu (người dùng giả lập)

Nguồn: `benchmark/prediction_benchmark_test.dart`, 100 người giả lập mỗi kiểu, học 120 việc rồi đoán 60 việc sau.

| Kiểu người dùng | App bật dự đoán | Tỉ lệ trễ chung | Cảnh báo đúng | Bắt được việc trễ |
| --- | --- | --- | --- | --- |
| Hay trễ việc học | 93/100 | 30,1% | 80,6% | 56,0% |
| Hay trễ cuối tuần và buổi tối | 96/100 | 38,0% | 72,2% | 42,9% |
| Trễ ngẫu nhiên, không có quy luật | 3/100 | 36,7% | 33,3% | 3,0% |

Dòng cuối là mong muốn: không có quy luật thì app im lặng. Học 400 việc mất khoảng 35 ms trên máy tính.

Dự báo chi tiêu, đo lại ngày 25/12/2026 sau khi tách khoản lớn một lần:

| Dự báo vào ngày | Nhân đều theo ngày | Dự báo của app |
| --- | --- | --- |
| 5 | sai 104,0% | sai 7,6% |
| 10 | sai 65,7% | sai 6,6% |
| 15 | sai 40,8% | sai 5,4% |
| 20 | sai 18,5% | sai 3,9% |

Cùng 100 người đó, nhưng mỗi người có thêm **một khoản 5 - 15 triệu** (học phí) vào ngày 1 - 5 của tháng đang đo:

| Dự báo vào ngày | Nhân đều theo ngày | App trước khi sửa | App hiện nay |
| --- | --- | --- | --- |
| 5 | sai 293,6% | sai 111,7% | sai 3,5% |
| 10 | sai 130,7% | sai 64,1% | sai 3,0% |
| 15 | sai 72,5% | sai 37,5% | sai 2,4% |
| 20 | sai 35,3% | sai 19,7% | sai 1,8% |

Khoản lớn một lần là khoản hơn 10 lần khoản thường gặp và hơn 7 ngày chi thường, chưa lặp lại ba lần. Hai ngưỡng này
chọn theo kinh nghiệm. Sai số ở bảng dưới nhỏ hơn bảng trên vì tổng chi cả tháng lớn hơn, không phải vì dễ đoán hơn.

**Hạn chế:** quy luật do bộ sinh đặt ra, có tiền trọ trả một lần mỗi tháng, nên cách cũ bất lợi rõ. Số này cho biết
thuật toán tìm lại được quy luật, **không phải** độ chính xác với người dùng thật.

## 11. AI chia nhỏ việc bằng mô hình ngôn ngữ (máy ảo, bản debug)

Đo ngày 25/12/2026 với mô hình đã tinh chỉnh `model-q4_k_m.gguf` (Qwen2.5 1.5B). Mỗi việc chạy một lần.

| Bản lời nhắc | Việc có từ 2 bước dùng được |
| --- | --- |
| Đầu tiên, chỉ có lời dặn | 6/8, nhưng nhiều bước vô nghĩa |
| Hiện nay, có 2 ví dụ mẫu và nhiệt độ 0,2 | 9/9 tên việc có dấu |

Thời gian 6 - 13 giây mỗi việc, lần đầu 22 giây vì phải nạp mô hình. "Dùng được" nghĩa là qua bộ lọc và đúng chủ đề
theo người phát triển đọc; vẫn có bước lạ, nên người dùng luôn phải chọn trước khi thêm. Tên việc **gõ không dấu**
thì mô hình hay hiểu sai hẳn ("sinh nhat me" thành chuyện pha sữa), app hiện lời nhắc gõ có dấu. Chưa đo trên điện
thoại, và chưa đo với mô hình gốc mà app tải về.

## 12. App tự học theo từng người (40 người dùng giả lập)

Nguồn: `benchmark/personal_benchmark_test.dart`. Đo ngày 25/12/2026. Tên quán và cách nói riêng do người phát triển
đặt ra, nên bảng này chỉ cho biết cơ chế học chạy đúng, **không phải độ chính xác với người thật**.

**Danh mục chi.** Mỗi người 200 khoản, 60% là quán chỉ họ mới biết thuộc nhóm nào, 40% gõ không dấu, và hai quán
quen đổi nhóm ở khoản thứ 100.

| Giai đoạn | Cách học cũ | Cách học mới |
| --- | --- | --- |
| Khoản 1 - 20 | 47,3% | 68,0% |
| Khoản 21 - 100 | 71,7% | 94,8% |
| Khoản 101 - 200 | 73,9% | 95,5% |
| Riêng hai quán đã đổi nhóm | 5,8% | 77,3% |

**Ý định của câu.** Lớp riêng học từ câu người dùng sửa hoặc xác nhận, và chỉ được bật khi tự kiểm tra thấy tốt hơn.

| Số câu đã học | Mạng có sẵn | Sau khi học | Số người được bật lớp riêng |
| --- | --- | --- | --- |
| 12 | 75,3% | 75,4% | 5/40 |
| 20 | 74,9% | 77,8% | 13/40 |
| 40 | 75,5% | 83,8% | 28/40 |
| 100 | 74,5% | 91,8% | 37/40 |

Với người bấm lung tung, lớp riêng chỉ bật ở 0 - 3/40 người và độ chính xác không đổi đáng kể. Trên 10 câu thông
thường, ít nhất 98% kết quả được giữ nguyên. Học 100 câu mất 66 ms trên máy tính.

## 13. Xong việc thì hỏi ghi tiền (200 người dùng giả lập)

Nguồn: `benchmark/task_money_benchmark_test.dart`. Đo ngày 25/12/2026. Chỉ đo trường hợp khó: tên việc **không** ghi
số tiền, app phải tự nhận ra từ các khoản người dùng từng ghi. Tên việc, ghi chú và số tiền do người phát triển đặt
ra, nên bảng này **không phải độ chính xác với người thật**.

**Đính chính (26/12/2026).** Con số "hỏi nhầm 0%" dưới đây chỉ đúng với tên việc không có con số nào. Bản đầu không
đo tên việc có con số, và khi đo thì app hỏi nhầm 39/42 ("Đi bộ 10000 bước", "Báo cáo doanh thu 500 triệu"). Xem bảng
thứ hai.

| Tên việc không có con số | Kết quả |
| --- | --- |
| Việc có tốn tiền, app có hỏi | 71,8% (1.436/2.000) |
| Việc không tốn tiền, app hỏi nhầm | 0% (0/8.000 lượt, trên 40 tên việc) |
| Số tiền đoán, sai trung bình | 9,3% |
| Số tiền đoán lệch không quá 20% | 89,1% |

App bỏ sót khi tên việc khác hẳn ghi chú cũ: "Gia hạn mạng" với "Internet FPT", "Trả tiền nhà" với "Tiền trọ",
"Trả tiền internet" với "Internet FPT". Cách ghép này so từ chứ không hiểu nghĩa. Cách ghép được chọn để ít hỏi nhầm,
đổi lại chịu bỏ sót. Số tiền đoán là trung vị của ba lần gần nhất, tức thống kê đơn giản, không phải mạng nơ-ron.

| Tên việc có con số | Hỏi nhầm khi không tốn tiền | Hỏi khi tốn tiền thật |
| --- | --- | --- |
| Bộ 1, trước khi sửa | 39/42 | 26/26 |
| Bộ 1, sau khi sửa | 0/42 | 25/26 |
| Bộ 2, sau khi sửa lần đầu (danh sách từ cấm) | 13/20 | 15/15 |
| Bộ 2, sau khi đổi sang tìm dấu hiệu trả tiền | 3/20 | 14/15 |
| **Bộ 3, chưa từng nhìn khi sửa** | **7/20** | **12/15** (13/15 sau khi sửa một ca rớt trên máy ảo) |

Chỉ dòng cuối là khách quan: với tên việc mới có con số, app còn hỏi nhầm khoảng một phần ba ("Trình sếp phương án
90tr"). Hỏi nhầm thì người dùng bấm "Không ghi"; bấm ba lần với cùng kiểu việc thì app thôi hỏi.

**Thử trên máy ảo Android.** `integration_test/life_links_device_test.dart` có 200 ca, chạy với kho mã hóa, mạng nơ-ron
và giao diện thật, ngày 25/12/2026. Lượt đầu (173 ca) đạt 139. 30 ca rớt vì một cảnh báo giao diện cũ, 4 ca còn lại do
hai lỗi của phần mới. Sau khi thêm ca và sửa, đạt 200/200. Chưa chạy trên điện thoại thật.

## 14. Câu phủ định, tiền chưa chi, câu kể

Nguồn: `benchmark/negation_benchmark_test.dart`, đo ngày 26/12/2026. "Đúng" ở ba dòng đầu nghĩa là trợ lý **không** đề
nghị hủy, ghi tiền hay thêm việc. Ba dòng sau là câu đối chứng, trợ lý phải làm đúng lệnh.

| Loại câu | Bộ 1, trước khi sửa | Bộ 1, sau khi sửa | Bộ 2, viết sau khi sửa |
| --- | --- | --- | --- |
| Bảo giữ lại ("khoan hủy họp nhóm") | 9/20 | 20/20 | **14/20** |
| Tiền chưa chi ("suýt mua áo 300k") | 9/20 | 19/20 | **13/20** |
| Kể chuyện ("hôm nay mệt quá") | 2/20 | 16/20 | **10/20** |
| Đối chứng: hủy việc | 8/8 | 8/8 | 8/8 |
| Đối chứng: ghi tiền | 14/16 | 15/16 | 14/16 |
| Đối chứng: thêm việc | 16/16 | 16/16 | 16/16 |

Bộ 1 được nhìn trong lúc sửa nên cao hơn thực tế; nên trích cột bộ 2. Cả hai bộ do người phát triển viết. Khi hiểu sai,
trợ lý vẫn chỉ đề nghị và chờ người dùng xác nhận, không tự hủy hay tự ghi.

**Phần học thêm.** Luật bắt các mẫu quen; một mô hình tuyến tính 16 KB học từ câu kể và câu phủ định bắt thêm phần còn
lại. Trên cụm từ chưa gặp nó nhận ra 52,5% các câu này và chặn nhầm 4,6% câu nhờ thật (khi đó app hiện nút "Thêm việc"
để người dùng bấm). Mạng nơ-ron chính giữ nguyên từng byte nên số liệu ở mục 6 và mục 9 không đổi.

## Hạn chế cần nêu khi trình bày

1. Mọi số liệu đo trên một máy Windows và một máy ảo. Chưa đo trên điện thoại thật.
2. Dữ liệu thuật toán là dữ liệu sinh ngẫu nhiên, không phải dữ liệu thật của người dùng.
3. Độ dao động của máy đo khá lớn. Số liệu nên ghi dạng khoảng hoặc trung vị.
4. Tóm tắt bằng model hiện không tạo được kết quả hợp lệ trên 6 thông báo đo được.
   Nếu hội đồng hỏi về tính năng này, nên nói rõ tình trạng này thay vì trình bày
   như đã hoạt động tốt.

## Cách chạy lại

```powershell
flutter test benchmark/personal_benchmark_test.dart -r expanded
```

```powershell
flutter test benchmark/task_money_benchmark_test.dart
```

```powershell
flutter test benchmark/negation_benchmark_test.dart
```

```powershell
flutter test benchmark/algorithm_benchmark_test.dart
```

```powershell
flutter test --coverage
```

```powershell
adb shell am start -W -n com.example.quan_ly_ca_nhan/.MainActivity
```
