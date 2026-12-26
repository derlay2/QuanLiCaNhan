# Mô hình hiểu câu tiếng Việt

Mạng nơ-ron nhỏ (0,5 MB) đi kèm app, chạy khi không có mạng. Mỗi câu cho ba kết
quả: ý định (thêm, dời, hủy việc, hỏi, khoản chi, khoản thu, khác), danh mục chi
tiêu và danh mục công việc. Số tiền và ngày giờ vẫn do luật đọc.

Ngoài ra có một phần nhỏ học riêng (16 KB, tuyến tính trên cùng đặc trưng) cho
biết câu là **nhờ làm** hay chỉ **kể / bảo đừng làm**: "khoan bỏ họp nhóm", "sáng
nay kẹt xe quá". Từng thử dồn các câu này vào mạng chính, nhưng phần đoán ý định
giảm khoảng 3 điểm trên cụm từ chưa gặp, nên tách ra và mạng chính giữ nguyên.

Kiến trúc mạng chính: từ, từ bỏ dấu, cặp từ và cụm 3 chữ cái → băm vào 16.384 ô → véc-tơ 32
chiều (int8) → lớp ẩn 64 ReLU → 3 đầu ra softmax. Viết bằng numpy trong
`mang.py`, chạy lại bằng Dart trong `lib/ai/sentence_model.dart`. Test
`test/sentence_model_test.dart` đối chiếu hai bản cho cùng kết quả.

## Huấn luyện lại

Cần Python có numpy, scipy, scikit-learn. Mất khoảng 1 phút.

```powershell
python ml/huan_luyen.py
```

Lệnh ghi đè `assets/models/hieu_cau.bin`, `test/fixtures/hieu_cau.json` và
`ml/ket_qua.json`. Sau đó chạy `flutter test`.

## Thu câu của người thật

**Hiện mô hình chỉ học từ câu tạm do người phát triển viết** (`tu_vung_tam.py`),
nên chưa có số đo nào với người dùng thật.

1. Mở https://script.google.com, tạo dự án mới, dán nội dung `tao_google_form.gs`
   rồi bấm Run. Link biểu mẫu hiện trong Execution log.
2. Gửi cho khoảng 10 người. Biểu mẫu có 50 tình huống và không thu email.
3. Trong Google Form: Responses > menu ba chấm > Download responses (.csv). Giải
   nén, đặt tệp `.csv` vào `ml/du_lieu/thu_thap/`. Thư mục này không lên kho mã.
4. Đọc lướt và xóa thông tin riêng nếu có người lỡ ghi, rồi huấn luyện lại.

30% số người được giữ riêng để kiểm tra, và câu của họ không bao giờ có trong phần
học. Kết quả nằm ở mục `nguoi_that_chua_gap` của `ml/ket_qua.json`.

## So sánh với PhoBERT

Chạy `python ml/xuat_phobert.py`, mở `phobert_colab.ipynb` trên Colab với GPU T4
và tải tệp `ml/du_lieu/thu_thap/phobert_du_lieu.json` lên. Chưa chạy lần nào.
