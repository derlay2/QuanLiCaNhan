/// Khóa ngày dạng `yyyy-MM-dd`, dùng làm khóa lưu các ngày đã hoàn thành.
String habitDayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Số ngày liên tiếp tính đến [today].
///
/// Nếu hôm nay chưa đánh dấu, chuỗi vẫn được giữ lại từ hôm qua: người dùng còn
/// thời gian trong ngày để làm thói quen. Chỉ khi cả hôm nay lẫn hôm qua đều trống
/// thì chuỗi mới về 0.
int habitCurrentStreak(Set<String> doneDays, DateTime today) {
  var cursor = DateTime(today.year, today.month, today.day);
  if (!doneDays.contains(habitDayKey(cursor))) {
    cursor = cursor.subtract(const Duration(days: 1));
  }
  var count = 0;
  while (doneDays.contains(habitDayKey(cursor))) {
    count++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return count;
}
