int _last = 0;

/// Mã mới cho một bản ghi, lấy từ giờ máy và luôn lớn hơn mã trước. Đồng hồ có
/// thể trả cùng một giá trị cho hai lần gọi liền nhau; dùng thẳng giờ máy thì
/// bản ghi sau đè mất bản ghi trước.
int newId() {
  final now = DateTime.now().microsecondsSinceEpoch;
  return _last = now > _last ? now : _last + 1;
}
