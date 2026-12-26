"""Từ vựng TẠM để sinh câu huấn luyện khi chưa có câu của người thật.

Do người phát triển viết, nên số đo trên dữ liệu sinh từ đây không nói lên độ
chính xác với người dùng thật. Khi có câu thu thập, train.py trộn thêm chúng.
"""


def _items(text):
    return [part.strip() for part in text.replace("\n", ",").split(",") if part.strip()]


EXPENSE = {
    "food": _items("""
        cơm trưa, cơm tấm, cơm gà, cơm văn phòng, cơm hộp, cơm bình dân, cơm rang, phở bò, phở gà, bún chả, bún bò huế,
        bún riêu, bún đậu mắm tôm, bún thịt nướng, bánh mì, bánh mì trứng, bánh cuốn, bánh xèo, bánh bao, bánh ngọt,
        bánh tráng trộn, mì tôm, mì cay, mì quảng, hủ tiếu, miến lươn, cháo lòng, cháo sườn, xôi sáng, xôi gà, ăn sáng,
        ăn trưa, ăn tối, ăn vặt, ăn khuya, ăn ngoài, ăn nhà hàng, ăn buffet, lẩu thái, lẩu bò, lẩu nướng, đồ nướng,
        gà rán, kfc, lotteria, jollibee, mcdonald, pizza, burger, sushi, trà sữa, trà đào, trà chanh, trà đá, cà phê,
        cafe sữa đá, bạc xỉu, cà phê highland, starbucks, phúc long, the coffee house, cộng cà phê, katinat, nước mía,
        nước ngọt, nước cam, sinh tố bơ, sữa chua, kem tràng tiền, chè bưởi, bia hơi, nhậu với bạn, rượu vang, đi chợ,
        mua rau, mua thịt, mua cá, mua trứng, mua gạo, mua trái cây, hoa quả, sữa tươi, đồ ăn vặt, đồ ăn cho cả tuần,
        thực phẩm, nguyên liệu nấu ăn, gia vị, nước mắm, dầu ăn, shopeefood, grabfood, đặt đồ ăn, liên hoan lớp,
        tiệc sinh nhật ở quán, ốc, chân gà, hải sản, ngô nướng, khoai chiên, xúc xích, snack, kẹo, bim bim, hạt điều
    """),
    "transport": _items("""
        đổ xăng, xăng xe máy, xăng ô tô, đi grab, grab về nhà, grab bike, be bike, xanh sm, gojek, taxi mai linh,
        taxi ra sân bay, xe ôm, vé xe buýt, vé tháng xe buýt, xe khách về quê, vé xe khách, limousine, vé tàu hỏa,
        vé tàu cát linh, vé máy bay, metro, gửi xe, tiền gửi xe tháng, vé gửi xe, đỗ xe, phí đỗ ô tô, cầu đường,
        phí cao tốc, vetc, thay nhớt, thay dầu, vá xe, vá lốp, thay lốp, sửa xe máy, bảo dưỡng xe, rửa xe, thuê xe máy,
        thuê ô tô, đi phà, sạc xe điện, thay ắc quy xe, đăng kiểm, mua mũ bảo hiểm, thay má phanh, đi lại, tiền xe về quê
    """),
    "shopping": _items("""
        áo thun, áo sơ mi, áo khoác, áo len, áo phao, áo dài, quần jean, quần tây, quần short, váy, váy cưới, đầm dự tiệc,
        giày thể thao, giày da, giày cao gót, dép tổ ong, sandal, tất, vớ, đồ lót, thắt lưng, ví da, túi xách, ba lô, balo,
        đồng hồ, kính râm, mũ lưỡi trai, trang sức, nhẫn, son môi, mỹ phẩm, kem chống nắng, sữa rửa mặt, nước hoa, dầu gội,
        sữa tắm, kem đánh răng, bàn chải, giấy vệ sinh, nước giặt, nước rửa bát, chổi lau nhà, nồi cơm điện, chảo, bát đĩa,
        ấm siêu tốc, quạt máy, đèn bàn, ga giường, chăn, gối, rèm cửa, bàn ghế, tủ quần áo, tai nghe, ốp lưng, cáp sạc,
        củ sạc, sạc dự phòng, chuột máy tính, bàn phím, laptop mới, điện thoại mới, máy ảnh, đặt shopee, đơn lazada,
        tiki, tiktok shop, siêu thị, winmart, đồ gia dụng, đồ chơi cho con, tã em bé, quần áo trẻ em, thức ăn cho mèo,
        cây cảnh, hoa tươi, đồ trang trí
    """),
    "bills": _items("""
        tiền điện, tiền nước, tiền điện nước, hóa đơn điện, hóa đơn nước, tiền mạng, internet, wifi, cáp quang, fpt,
        viettel, tiền nhà, tiền trọ, tiền phòng, thuê nhà, thuê phòng, tiền cọc phòng, phí chung cư, phí quản lý, tiền rác,
        phí vệ sinh, tiền gas, đổi bình gas, cước điện thoại, nạp điện thoại, nạp thẻ, nạp 4g, gói data, truyền hình cáp,
        trả góp laptop, trả góp điện thoại, trả góp xe, trả thẻ tín dụng, phí ngân hàng, phí sms banking, phí thường niên thẻ,
        thuế, thuế thu nhập, phí dịch vụ tòa nhà, tiền giặt ủi, giặt là, sửa ống nước, sửa điều hòa, tiền giúp việc,
        phí giữ chỗ, phí duy trì tài khoản
    """),
    "entertainment": _items("""
        xem phim, vé cgv, vé phim, bắp nước rạp phim, netflix, spotify, youtube premium, vé concert, vé ca nhạc, vé hòa nhạc,
        đi bar, karaoke, đi hát, chơi game, nạp game, nạp liên quân, mua skin, steam, máy chơi game, net, quán net, bida,
        bi a, bowling, công viên nước, khu vui chơi, sở thú, vé tham quan, bảo tàng, du lịch đà lạt, tour sapa, khách sạn,
        homestay, đi phượt, cắm trại, câu cá, vé bóng đá, board game, boardgame, truyện tranh, đi chơi với người yêu, vé số,
        xổ số, thuê sân bóng, sân cầu lông, patin, chơi cầu lông, phòng trà, xem kịch, lễ hội, vé triển lãm
    """),
    "health": _items("""
        mua thuốc, thuốc cảm, thuốc ho, thuốc đau đầu, thuốc dạ dày, nhà thuốc long châu, pharmacity, khám bệnh, khám răng,
        khám mắt, khám tổng quát, khám da liễu, khám thai, nhổ răng, trám răng, niềng răng, lấy cao răng, nha khoa,
        xét nghiệm máu, siêu âm, chụp x quang, viện phí, nằm viện, tiêm vắc xin, tiêm phòng, vitamin, thực phẩm chức năng,
        khẩu trang, nước muối, băng gạc, kính cận, thay tròng kính, kính áp tròng, tập gym, thẻ gym, thuê pt, tập yoga,
        đi bơi, vé bơi, whey protein, massage trị liệu, châm cứu, vật lý trị liệu, tư vấn tâm lý, bảo hiểm y tế,
        bảo hiểm sức khỏe, máy đo huyết áp, que thử, dầu gió, cao dán
    """),
    "education": _items("""
        học phí, đóng học, học thêm, học thêm toán, học tiếng anh, khóa học online, khóa học lập trình, khóa ielts,
        lệ phí thi, lệ phí toeic, thi bằng lái, học lái xe, gia sư, sách giáo khoa, giáo trình, mua sách, tiểu thuyết,
        vở, vở ô ly, bút bi, bút chì, thước kẻ, máy tính cầm tay, photo tài liệu, in tài liệu, in luận văn, đóng quyển đồ án,
        quỹ lớp, đồng phục học sinh, udemy, coursera, tài khoản chatgpt học tập, học đàn, học vẽ, học nhảy, học bơi cho con,
        học phí mẫu giáo, tiền học cho con, dụng cụ học tập, giấy a4, cặp sách, hội thảo, chứng chỉ tin học
    """),
    "other_expense": _items("""
        mừng cưới, đi đám cưới, đám ma, phúng viếng, đám giỗ, cho mẹ, biếu bố mẹ, gửi tiền về nhà, gửi về quê, cho em,
        cho bạn vay, trả nợ, trả nợ bạn, từ thiện, ủng hộ bão lụt, quyên góp, công đức chùa, lễ chùa, quà sinh nhật bạn,
        quà tết, quà 20/11, quà cho người yêu, lì xì cháu, lì xì tết, cắt tóc, làm tóc, nhuộm tóc, làm móng, làm nail,
        nộp phạt giao thông, phạt nguội, làm hộ chiếu, công chứng giấy tờ, làm lại căn cước, phí chuyển phát, gửi hàng,
        tiền ship, mất tiền, bị mất ví, quỹ công ty, tiền mai mối, thú y, khám cho mèo, chụp ảnh thẻ, chụp kỷ yếu,
        thắp hương, vàng mã, linh tinh, chi lặt vặt
    """),
}

INCOME = _items("""
    lương, lương tháng 12, nhận lương, lương part time, lương làm thêm, tiền công, thưởng tết, thưởng dự án, thưởng kpi,
    tháng lương 13, tiền hoa hồng, bán đồ cũ, bán hàng online, bán laptop cũ, bán xe, tiền dạy thêm, dạy gia sư,
    làm freelance, nhận tiền thiết kế, mẹ cho, bố chuyển khoản, bố mẹ gửi, bà cho tiền, được lì xì, được tặng, bạn trả nợ,
    khách trả tiền, khách chuyển cọc, công ty hoàn ứng, hoàn tiền shopee, hoàn thuế, lãi tiết kiệm, lãi ngân hàng,
    cổ tức, học bổng, trợ cấp, phụ cấp ăn trưa, tiền thuê nhà khách trả, cho thuê phòng, trúng số, trúng thưởng, thu nợ,
    thanh lý đồ, nhuận bút, tiền tăng ca, trực đêm được trả, chạy xe ôm được, bán rau được, ví momo hoàn tiền
""")

TASK = {
    "work": _items("""
        họp nhóm dự án, họp giao ban, họp với sếp, họp khách hàng, gặp đối tác, gửi báo cáo tuần, viết báo cáo tháng,
        nộp báo cáo doanh thu, làm slide thuyết trình, chuẩn bị thuyết trình cho khách, gửi email cho khách, trả lời email,
        gọi cho khách hàng, ký hợp đồng, soạn hợp đồng, gửi báo giá, làm bảng lương, chấm công, phỏng vấn ứng viên,
        đi phỏng vấn xin việc, nộp cv, viết kế hoạch quý, duyệt ngân sách phòng, review code, sửa bug, deploy bản mới,
        test phần mềm, thiết kế banner, viết content, đăng bài fanpage, quay video sản phẩm, kiểm kho, nhập hàng,
        giao hàng cho khách, xuất hóa đơn, đối soát công nợ, trực ca đêm, đổi ca, bàn giao công việc, đào tạo nhân viên mới,
        xin nghỉ phép, công tác đà nẵng, chốt đơn, livestream bán hàng, gửi tài liệu cho kế toán, họp online trên zoom,
        deadline dự án, thi công công trình, khảo sát mặt bằng, làm việc với nhà cung cấp
    """),
    "study": _items("""
        làm bài tập toán, nộp bài tập lớn, ôn thi cuối kỳ, thi giữa kỳ, thi toeic, thi bằng lái, học từ vựng, học tiếng anh,
        học tiếng nhật, luyện nghe ielts, luyện viết, đọc giáo trình, đọc chương 3, viết tiểu luận, làm luận văn, làm đồ án,
        bảo vệ đồ án, gặp giảng viên hướng dẫn, đăng ký môn học, đăng ký tín chỉ, nộp học phí, học nhóm, lên thư viện,
        mượn sách thư viện, trả sách thư viện, làm quiz, kiểm tra 15 phút, thuyết trình môn triết, soạn bài, chép bài,
        học online, xem bài giảng, thực hành thí nghiệm, nộp đơn học bổng, học lập trình, làm bài thực hành java,
        ôn lý thuyết lái xe, học thuộc bài thơ, vẽ sơ đồ tư duy, viết nhật ký thực tập, seminar ở trường, họp phụ huynh lớp
    """),
    "health": _items("""
        tập gym, chạy bộ, chạy bộ công viên, tập yoga, đi bơi, đạp xe, đá bóng với đội, đánh cầu lông, tập bụng, đi bộ,
        thiền, uống thuốc, uống vitamin, uống nước, uống thuốc huyết áp, khám răng, khám mắt, khám sức khỏe định kỳ,
        tái khám, đi bệnh viện, đặt lịch bác sĩ, tiêm vắc xin, xét nghiệm máu, lấy kết quả xét nghiệm, đo huyết áp,
        cân lại cân nặng, ngủ sớm, dậy sớm tập thể dục, thay băng vết thương, vật lý trị liệu, nhổ răng khôn, siêu âm thai,
        mua thuốc cho bà, nhỏ mắt, giãn cơ, tập giảm cân, ăn kiêng, nhịn ăn gián đoạn, hiến máu
    """),
    "personal": _items("""
        đi chợ, mua sữa, mua quà sinh nhật, sinh nhật mẹ, sinh nhật bạn, gọi cho mẹ, về quê, thăm ông bà, đón con, đưa con đi học,
        đi siêu thị, nấu cơm, rửa bát, giặt đồ, phơi quần áo, dọn phòng, lau nhà, đổ rác, tưới cây, cho mèo ăn, tắm cho chó,
        sửa xe, rửa xe, thay nhớt, cắt tóc, đi ăn cưới, đám cưới bạn, đi cà phê với bạn, hẹn hò, xem phim với người yêu,
        đi chơi đà lạt, đặt vé máy bay, đặt khách sạn, đóng tiền điện, trả tiền nhà, nộp tiền trọ, gia hạn wifi, đổi bình gas,
        làm hộ chiếu, làm căn cước, ra ngân hàng, rút tiền, gửi bưu phẩm, nhận hàng shopee, trả hàng, sửa điện thoại,
        chuyển nhà, họp lớp cũ, liên hoan gia đình, giỗ ông, đi chùa, gói bánh chưng, chụp ảnh gia đình
    """),
}

WHEN = _items("""
    mai, ngày mai, sáng mai, chiều mai, tối nay, chiều nay, hôm nay, thứ 2, thứ sáu, thứ 7, chủ nhật, cuối tuần, tuần sau,
    ngày kia, ngày 15, 20/12, ngày 5 tháng 1, lúc 9h, 7 giờ sáng, 15h30, lúc 8 giờ tối, 17h mai, 9h sáng thứ 3, trước 5 giờ chiều,
    trong 2 tiếng nữa, 30 phút nữa, từ 9h đến 11h, mỗi ngày, hàng tuần, thứ 2 4 6, đầu tháng, cuối tháng
""")

AMOUNT = _items("""
    35k, 50k, 120k, 15k, 20 nghìn, 80 nghìn, 45000, 250.000, 1tr, 1tr2, 2 triệu, 5 triệu rưỡi, 300k, 99k, 12k, 500 nghìn,
    1.500.000, 65 ngàn, 3tr5, 200
""")

ADD = _items("""
    {t} {w}, {w} {t}, {t} {w}, {w} {t}, thêm {t} {w}, nhắc tôi {t} {w}, nhắc mình {w} {t}, đặt lịch {t} {w}, tạo việc {t} {w},
    phải {t} {w}, nhớ {t} {w}, {w} phải {t}, đừng quên {t} {w}, {t} {w} nhé, lên lịch {t} {w}, thêm công việc {t}, {t}, cần {t} {w},
    ghi lại giúp mình {w} {t}, {w} có {t}, {t} gấp, {w} mình {t}, đặt báo thức {w} để {t}
""")
MOVE = _items("""
    dời {t} sang {w}, chuyển {t} sang {w}, đổi {t} qua {w}, lùi {t} lại {w}, hoãn {t} tới {w}, {t} chuyển thành {w},
    đẩy {t} lên {w}, đổi giờ {t} thành {w}, dời lịch {t} qua {w}, {t} dời sang {w} nhé, để {t} sang {w} đi
""")
CANCEL = _items("""
    hủy {t}, xóa {t}, bỏ {t}, hủy lịch {t}, xóa việc {t}, không {t} nữa, thôi không {t} nữa, bỏ việc {t} đi, hủy {t} {w},
    {t} bị hủy rồi, xóa giúp mình {t}, gỡ {t} khỏi lịch
""")
ASK = _items("""
    {t} lúc mấy giờ, khi nào {t}, bao giờ {t}, {w} có việc gì, {w} có gì không, {w} mình có lịch gì, việc nào quá hạn,
    còn bao nhiêu việc, nên làm gì trước, tuần này có gì, có việc gì gấp không, mấy giờ {t}, lịch {w} thế nào, {w} rảnh không,
    tháng này chi bao nhiêu, tôi tiêu hết bao nhiêu rồi, tuần trước chi bao nhiêu, còn bao nhiêu ngân sách,
    tháng này chi nhiều hơn tháng trước không, tiền {e} tháng này bao nhiêu, tôi chi cho {e} bao nhiêu, chỉ số bmi của tôi,
    {w} mình rảnh không, {w} có bận gì không, hôm nay tập gì, tôi có béo không, lịch tập tuần này, đã xong {t} chưa, {t} đã làm chưa, tổng thu nhập tháng này,
    khoản nào tốn nhất, xem lịch {w}, cho xem việc {w}, liệt kê việc {w}, tóm tắt tuần này, hôm qua tiêu gì
""")
MONEY = _items("""
    {e} {a}, {e} {a}, {e} {a}, {e} {a}, {a} {e}, {e} hết {a}, mua {e} {a}, trả {e} {a}, {e} {a} hôm qua, sáng nay {e} {a}, chi {a} {e},
    {e} {a} rồi, đã {e} {a}, hôm nay {e} {a} rồi, trưa nay {e} {a}, chi {e} hết {a} rồi, ghi {e} {a}, vừa {e} {a}, mất {a} tiền {e}, {e} giá {a}, {e} tốn {a}, tối qua {e} {a}, thanh toán {e} {a}, {e}
""")
MONEY_IN = _items("""
    {e} {a}, {e} {a}, {e} {a}, {a} {e}, {e} được {a}, hôm nay {e} {a}, ghi thu {e} {a}, thu {a} {e}, {e}, vừa {e} {a}, hôm qua {e} {a}
""")
OTHER = _items("""
    xin chào, chào bạn, hello, hi, cảm ơn, cảm ơn nhé, ok, được rồi, bạn là ai, bạn tên gì, bạn làm được gì, giúp tôi với,
    gọi 0912345678, số của lan là 0987654321, nặng 65kg cao 170, mình cao 1m7, cân nặng 60kg, đặt ngân sách 3tr,
    ngân sách tháng này 5 triệu, mật khẩu wifi 12345678, phòng 302, nhà số 15, đọc được 50 trang,
    thời tiết hôm nay thế nào, trời có mưa không, kể chuyện cười đi, giá vàng hôm nay, tỷ giá đô la, ai là tổng thống mỹ,
    dịch câu này sang tiếng anh, viết bài thơ về mùa thu, tôi buồn quá, mệt quá, chán ghê, hát cho tôi nghe, 1 cộng 1 bằng mấy,
    thủ đô của pháp là gì, đội nào vô địch world cup, nấu phở như thế nào, cách làm bánh flan, bật nhạc lên, mở youtube,
    tắt đèn đi, bạn có thông minh không, bạn có người yêu chưa, asdfgh, test, thử xem, alo alo, haha, ừ, không, đúng rồi,
    hôm nay ngày mấy, bây giờ là mấy giờ, đường nào đi gần nhất, làm sao để giàu, có nên mua cổ phiếu không, ngủ ngon nhé
""")

# Câu nhắc tới việc hay tiền nhưng KHÔNG nhờ làm gì. Cả ba nhóm chỉ dạy phần "nhờ hay kể".
# benchmark/negation_benchmark_test.dart là bộ kiểm tra: không chép câu ở đó vào đây.
KEEP = _items("""
    đừng hủy {t}, đừng xóa {t} nhé, đừng bỏ {t}, đừng dời {t}, đừng có hủy {t}, đừng vội xóa {t}, khoan xóa {t} đã, khoan bỏ {t},
    khoan hãy dời {t}, chưa hủy {t} đâu, chưa cần dời {t}, không cần hủy {t}, không phải xóa {t}, không được bỏ {t},
    ai bảo xóa {t}, ai nói hủy {t}, ai cho dời {t}, ai kêu bỏ {t}, sao lại xóa {t}, sao phải dời {t}, cấm xóa {t}, cấm bỏ {t},
    {t} vẫn giữ nhé, {t} vẫn như cũ, {t} không đổi gì, {t} vẫn đúng giờ, giữ {t} lại, giữ nguyên lịch {t}, giữ nguyên {t} {w},
    vẫn giữ {t} {w}, cứ để {t} như vậy, để yên {t} đấy, {t} đâu có hủy, mình có bỏ {t} đâu, {t} chưa hủy, không dời {t} nữa,
    thôi khỏi hủy {t}, thôi không xóa {t} nữa, chớ hủy {t}, chớ dời {t}, {t} không bị hủy, {t} không dời
""")
UNPAID = _items("""
    chưa trả {e} {a}, chưa mua {e} {a}, chưa đóng {e} {a}, {e} {a} chưa trả, {e} {a} chưa đóng, chưa thanh toán {e} {a},
    không mua {e} {a}, không trả {e} {a} nữa, thôi không mua {e} {a} nữa, khỏi mua {e} {a}, đừng mua {e} {a}, suýt trả {e} {a},
    suýt nữa mua {e} {a}, xém mua {e} {a}, quên trả {e} {a}, quên mua {e} {a}, để dành {a} mua {e}, để dành {a}, đang gom {a} mua {e},
    tiết kiệm {a} cho {e}, định mua {e} {a}, tính mua {e} {a}, muốn mua {e} {a}, sẽ mua {e} {a}, {e} {a} mắc quá, {e} {a} rẻ ghê,
    {e} {a} đắt thế, {e} những {a}, còn nợ {a} tiền {e}, còn thiếu {a} tiền {e}, giá {e} là {a}, {e} đang giảm còn {a}, ước có {a}
""")
STORY = _items("""
    {d} {s}, {d} {s}, {d} {s}, {d} mình {s}, {d} tôi {s}, {s}, mình {s}, {s} {d}
""")
DAY = _items("""
    hôm nay, sáng nay, trưa nay, chiều nay, tối nay, hôm qua, tối qua, đêm qua, sáng hôm qua, dạo này, tuần này, tuần trước,
    tháng trước, cuối tuần rồi, mấy hôm nay, nãy giờ
""")
STATE = _items("""
    mệt rã rời, mệt phờ, mệt lử, buồn quá, buồn ghê, vui quá, vui lắm, chán ghê, đói meo, đói quá, khát nước, đau lưng, đau bụng,
    nhức đầu, hơi sốt, bị cảm, ốm cả ngày, mỏi chân, căng thẳng quá, stress ghê, lười quá, buồn ngủ quá, khó ngủ, ngủ có 4 tiếng,
    ngủ 8 tiếng, ngủ ngon lắm, thức tới 2h sáng, dậy muộn, dậy lúc 9h, ngủ quên, trời lạnh ghê, trời nóng quá, trời âm u, nắng gắt,
    đường đông quá, tắc đường, lỡ xe, trễ làm, bị sếp mắng, sếp vui ghê, thầy khó quá, đề khó lắm, thi được 8 điểm, được điểm cao,
    cãi nhau với bạn, gặp lại bạn cũ vui lắm, ăn ngon lắm, ăn nhiều quá, no căng bụng, chưa ăn gì, làm mãi không xong, làm được ít việc,
    xong nhiều việc, đi chơi vui lắm, đi bộ mỏi chân, chạy được 5 cây, đội mình thắng, đội mình thua, phim hay ghê, phim dở quá,
    mất điện, mất mạng, điện thoại hỏng, mèo ốm, nhà có khách, nhà đông người, 22 tuổi, 30 tuổi, sinh năm 2003, học năm ba,
    làm kế toán, là sinh viên, quê ở Huế, sống một mình, có hai em gái, nuôi một con chó, thích đọc sách, ghét dậy sớm,
    là thứ hai rồi, là chủ nhật, cuối tuần rồi, nhanh quá, rảnh ghê, bận quá, chẳng làm được gì
""")
