"""50 tình huống để xin câu của người thật. Nhãn gắn sẵn theo tình huống.

Tình huống cố ý không dùng từ khóa mà app đang bắt. Chạy tệp này để sinh
ml/tao_google_form.gs, dán vào script.google.com để tạo biểu mẫu.
"""
import json
from pathlib import Path

# (mã, ý định, danh mục, tình huống)
QUESTIONS = [
    ("C01", "expense", "food", "Bạn vừa ăn xong bữa giữa ngày, hết khoảng 40 nghìn."),
    ("C02", "expense", "food", "Bạn mua một ly nước ở quán quen."),
    ("C03", "expense", "food", "Tối qua bạn đi ăn với nhóm bạn, phần bạn khoảng 200 nghìn."),
    ("C04", "expense", "food", "Bạn mua đồ về nấu cho mấy ngày tới."),
    ("C05", "expense", "transport", "Bạn vừa nạp nhiên liệu cho xe."),
    ("C06", "expense", "transport", "Bạn đặt xe công nghệ đi học hoặc đi làm."),
    ("C07", "expense", "transport", "Xe bạn hỏng dọc đường, phải trả tiền thợ."),
    ("C08", "expense", "shopping", "Bạn mua một món đồ để mặc."),
    ("C09", "expense", "shopping", "Bạn đặt một món trên mạng, hàng vừa giao tới."),
    ("C10", "expense", "shopping", "Bạn mua một món đồ dùng trong nhà."),
    ("C11", "expense", "bills", "Bạn trả khoản cố định hằng tháng cho chỗ ở."),
    ("C12", "expense", "bills", "Bạn trả tiền dùng mạng hoặc điện thoại."),
    ("C13", "expense", "entertainment", "Bạn trả tiền cho một hoạt động giải trí cuối tuần."),
    ("C14", "expense", "entertainment", "Bạn trả tiền cho một ứng dụng nghe nhạc, xem phim hoặc trò chơi."),
    ("C15", "expense", "health", "Bạn bị ốm và phải mua thứ gì đó để chữa."),
    ("C16", "expense", "health", "Bạn trả tiền cho nơi tập luyện hoặc phòng khám."),
    ("C17", "expense", "education", "Bạn trả một khoản cho việc học."),
    ("C18", "expense", "education", "Bạn mua dụng cụ hoặc tài liệu để học."),
    ("C19", "expense", "other_expense", "Bạn đưa tiền cho người thân, hoặc góp vào dịp cưới hỏi."),
    ("C20", "expense", "other_expense", "Bạn chi một khoản không biết xếp vào nhóm nào."),
    ("C21", "income", "", "Bạn vừa có tiền từ công việc của mình."),
    ("C22", "income", "", "Người nhà vừa chuyển tiền cho bạn."),
    ("C23", "income", "", "Bạn bán lại một món đồ không dùng nữa."),
    ("C24", "income", "", "Một người trả lại tiền đã mượn bạn."),
    ("C25", "add_task", "work", "Bạn cần nhớ một buổi gặp với nhóm hoặc cấp trên vào sáng mai."),
    ("C26", "add_task", "work", "Bạn phải gửi một thứ cho người khác trước cuối tuần."),
    ("C27", "add_task", "work", "Bạn có việc ở chỗ làm vào một ngày cụ thể trong tháng tới."),
    ("C28", "add_task", "study", "Bạn có một bài phải hoàn thành cho môn học."),
    ("C29", "add_task", "study", "Bạn sắp có một buổi thi."),
    ("C30", "add_task", "study", "Bạn muốn dành thời gian học vào vài buổi tối trong tuần."),
    ("C31", "add_task", "health", "Bạn muốn vận động đều đặn mỗi sáng."),
    ("C32", "add_task", "health", "Bạn có hẹn ở phòng khám tuần sau."),
    ("C33", "add_task", "health", "Bạn cần được nhắc dùng thuốc đúng giờ."),
    ("C34", "add_task", "personal", "Bạn có một việc nhà cần làm tối nay."),
    ("C35", "add_task", "personal", "Sắp tới dịp đặc biệt của một người thân."),
    ("C36", "add_task", "personal", "Bạn cần mua vài thứ trên đường về."),
    ("C37", "move_task", "", "Buổi gặp nhóm chiều nay phải để sang hôm khác."),
    ("C38", "move_task", "", "Lịch tập sáng mai bạn muốn làm muộn hơn hai tiếng."),
    ("C39", "move_task", "", "Bạn chưa kịp làm bài và muốn để sang tuần sau."),
    ("C40", "cancel_task", "", "Buổi đi chơi cuối tuần không diễn ra nữa."),
    ("C41", "cancel_task", "", "Bạn ghi nhầm một việc và không muốn thấy nó nữa."),
    ("C42", "ask", "", "Bạn muốn biết ngày mai mình bận những gì."),
    ("C43", "ask", "", "Bạn quên mất giờ của một cuộc hẹn đã ghi."),
    ("C44", "ask", "", "Bạn muốn biết từ đầu tháng tới giờ đã tiêu hết bao nhiêu."),
    ("C45", "ask", "", "Bạn muốn biết khoản nào đang tốn nhiều nhất."),
    ("C46", "ask", "", "Bạn muốn biết còn việc nào trễ không."),
    ("C47", "ask", "", "Bạn nhiều việc quá và muốn app gợi ý việc nên bắt đầu trước."),
    ("C48", "ask", "", "Bạn muốn biết cơ thể mình có cân đối không."),
    ("C49", "other", "", "Bạn chào hoặc nói một câu xã giao với trợ lý."),
    ("C50", "other", "", "Bạn hỏi trợ lý một điều không liên quan tới app."),
]

if __name__ == "__main__":
    out = Path(__file__).with_name("tao_google_form.gs")
    rows = json.dumps([[c, s] for c, _, _, s in QUESTIONS], ensure_ascii=False, indent=2)
    out.write_text(
        "// Dán vào https://script.google.com rồi bấm Run. Link biểu mẫu hiện ở Execution log.\n"
        "// Sinh tự động từ phieu_thu_thap.py, không sửa tay.\n"
        "function taoBieuMau() {\n"
        "  const cau = " + rows.replace("\n", "\n  ") + ";\n"
        "  const f = FormApp.create('Bạn sẽ gõ câu này thế nào?');\n"
        "  f.setDescription('Mỗi mục là một tình huống. Hãy viết đúng câu bạn sẽ gõ nhanh vào app ghi chú trên điện thoại: '\n"
        "    + 'viết tắt, không dấu, sai chính tả đều được. Tự chọn chi tiết và số tiền, đừng chép lại lời đề. '\n"
        "    + 'Không ghi tên thật, số điện thoại hay thông tin riêng. Câu trả lời ẩn danh, chỉ dùng để huấn luyện và '\n"
        "    + 'kiểm tra mô hình trong đồ án sinh viên. Bỏ trống câu nào cũng được.');\n"
        "  f.setCollectEmail(false);\n"
        "  cau.forEach(([ma, mo]) => f.addTextItem().setTitle(ma + '. ' + mo));\n"
        "  Logger.log('Gửi link này cho người góp câu: ' + f.getPublishedUrl());\n"
        "}\n", encoding="utf-8", newline="\n")
    print("Đã ghi", out.name)
