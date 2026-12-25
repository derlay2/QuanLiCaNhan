// Dán vào https://script.google.com rồi bấm Run. Link biểu mẫu hiện ở Execution log.
// Sinh tự động từ phieu_thu_thap.py, không sửa tay.
function taoBieuMau() {
  const cau = [
    [
      "C01",
      "Bạn vừa ăn xong bữa giữa ngày, hết khoảng 40 nghìn."
    ],
    [
      "C02",
      "Bạn mua một ly nước ở quán quen."
    ],
    [
      "C03",
      "Tối qua bạn đi ăn với nhóm bạn, phần bạn khoảng 200 nghìn."
    ],
    [
      "C04",
      "Bạn mua đồ về nấu cho mấy ngày tới."
    ],
    [
      "C05",
      "Bạn vừa nạp nhiên liệu cho xe."
    ],
    [
      "C06",
      "Bạn đặt xe công nghệ đi học hoặc đi làm."
    ],
    [
      "C07",
      "Xe bạn hỏng dọc đường, phải trả tiền thợ."
    ],
    [
      "C08",
      "Bạn mua một món đồ để mặc."
    ],
    [
      "C09",
      "Bạn đặt một món trên mạng, hàng vừa giao tới."
    ],
    [
      "C10",
      "Bạn mua một món đồ dùng trong nhà."
    ],
    [
      "C11",
      "Bạn trả khoản cố định hằng tháng cho chỗ ở."
    ],
    [
      "C12",
      "Bạn trả tiền dùng mạng hoặc điện thoại."
    ],
    [
      "C13",
      "Bạn trả tiền cho một hoạt động giải trí cuối tuần."
    ],
    [
      "C14",
      "Bạn trả tiền cho một ứng dụng nghe nhạc, xem phim hoặc trò chơi."
    ],
    [
      "C15",
      "Bạn bị ốm và phải mua thứ gì đó để chữa."
    ],
    [
      "C16",
      "Bạn trả tiền cho nơi tập luyện hoặc phòng khám."
    ],
    [
      "C17",
      "Bạn trả một khoản cho việc học."
    ],
    [
      "C18",
      "Bạn mua dụng cụ hoặc tài liệu để học."
    ],
    [
      "C19",
      "Bạn đưa tiền cho người thân, hoặc góp vào dịp cưới hỏi."
    ],
    [
      "C20",
      "Bạn chi một khoản không biết xếp vào nhóm nào."
    ],
    [
      "C21",
      "Bạn vừa có tiền từ công việc của mình."
    ],
    [
      "C22",
      "Người nhà vừa chuyển tiền cho bạn."
    ],
    [
      "C23",
      "Bạn bán lại một món đồ không dùng nữa."
    ],
    [
      "C24",
      "Một người trả lại tiền đã mượn bạn."
    ],
    [
      "C25",
      "Bạn cần nhớ một buổi gặp với nhóm hoặc cấp trên vào sáng mai."
    ],
    [
      "C26",
      "Bạn phải gửi một thứ cho người khác trước cuối tuần."
    ],
    [
      "C27",
      "Bạn có việc ở chỗ làm vào một ngày cụ thể trong tháng tới."
    ],
    [
      "C28",
      "Bạn có một bài phải hoàn thành cho môn học."
    ],
    [
      "C29",
      "Bạn sắp có một buổi thi."
    ],
    [
      "C30",
      "Bạn muốn dành thời gian học vào vài buổi tối trong tuần."
    ],
    [
      "C31",
      "Bạn muốn vận động đều đặn mỗi sáng."
    ],
    [
      "C32",
      "Bạn có hẹn ở phòng khám tuần sau."
    ],
    [
      "C33",
      "Bạn cần được nhắc dùng thuốc đúng giờ."
    ],
    [
      "C34",
      "Bạn có một việc nhà cần làm tối nay."
    ],
    [
      "C35",
      "Sắp tới dịp đặc biệt của một người thân."
    ],
    [
      "C36",
      "Bạn cần mua vài thứ trên đường về."
    ],
    [
      "C37",
      "Buổi gặp nhóm chiều nay phải để sang hôm khác."
    ],
    [
      "C38",
      "Lịch tập sáng mai bạn muốn làm muộn hơn hai tiếng."
    ],
    [
      "C39",
      "Bạn chưa kịp làm bài và muốn để sang tuần sau."
    ],
    [
      "C40",
      "Buổi đi chơi cuối tuần không diễn ra nữa."
    ],
    [
      "C41",
      "Bạn ghi nhầm một việc và không muốn thấy nó nữa."
    ],
    [
      "C42",
      "Bạn muốn biết ngày mai mình bận những gì."
    ],
    [
      "C43",
      "Bạn quên mất giờ của một cuộc hẹn đã ghi."
    ],
    [
      "C44",
      "Bạn muốn biết từ đầu tháng tới giờ đã tiêu hết bao nhiêu."
    ],
    [
      "C45",
      "Bạn muốn biết khoản nào đang tốn nhiều nhất."
    ],
    [
      "C46",
      "Bạn muốn biết còn việc nào trễ không."
    ],
    [
      "C47",
      "Bạn nhiều việc quá và muốn app gợi ý việc nên bắt đầu trước."
    ],
    [
      "C48",
      "Bạn muốn biết cơ thể mình có cân đối không."
    ],
    [
      "C49",
      "Bạn chào hoặc nói một câu xã giao với trợ lý."
    ],
    [
      "C50",
      "Bạn hỏi trợ lý một điều không liên quan tới app."
    ]
  ];
  const f = FormApp.create('Bạn sẽ gõ câu này thế nào?');
  f.setDescription('Mỗi mục là một tình huống. Hãy viết đúng câu bạn sẽ gõ nhanh vào app ghi chú trên điện thoại: '
    + 'viết tắt, không dấu, sai chính tả đều được. Tự chọn chi tiết và số tiền, đừng chép lại lời đề. '
    + 'Không ghi tên thật, số điện thoại hay thông tin riêng. Câu trả lời ẩn danh, chỉ dùng để huấn luyện và '
    + 'kiểm tra mô hình trong đồ án sinh viên. Bỏ trống câu nào cũng được.');
  f.setCollectEmail(false);
  cau.forEach(([ma, mo]) => f.addTextItem().setTitle(ma + '. ' + mo));
  Logger.log('Gửi link này cho người góp câu: ' + f.getPublishedUrl());
}
