/// Cấp `updatedAt` cho đồng bộ "bản mới thắng".
///
/// Đồng hồ điện thoại có thể chậm hơn máy khác. Nếu chỉ lấy giờ máy, một chỉnh
/// sửa làm sau vẫn có thể mang mốc nhỏ hơn bản nó vừa sửa và bị coi là cũ. Vì
/// vậy mốc mới luôn lớn hơn mọi mốc đã biết của cùng bản ghi.
class SyncClock {
  SyncClock._();

  /// Mốc cũ vượt giờ máy quá khoảng này là do đồng hồ từng bị đặt sai, không
  /// phải do lệch thông thường. Bỏ qua để bản ghi không bị kẹt ở tương lai.
  static const maxTrustedSkew = Duration(days: 1);

  static final Map<String, DateTime> _issued = {};

  /// Mốc cho thay đổi mới của bản ghi [id]; [previous] là mốc bản đang có.
  /// Kết quả tròn mili giây, đúng độ chính xác được lưu trên máy chủ.
  static DateTime next(String id, DateTime? previous, {DateTime? now}) {
    var result = _toMillis(now ?? DateTime.now());
    final latestTrusted = result.add(maxTrustedSkew);
    for (final known in [previous, _issued[id]]) {
      if (known == null || known.isAfter(latestTrusted)) {
        continue;
      }
      final after = _toMillis(known).add(const Duration(milliseconds: 1));
      if (after.isAfter(result)) {
        result = after;
      }
    }
    return _issued[id] = result;
  }

  /// Mốc thay cho mốc bị máy chủ từ chối, khi đồng hồ từng chạy nhanh nay đã
  /// đúng lại: giờ hiện tại, và luôn mới hơn bản [onServer].
  static DateTime reissue(String id, DateTime? onServer, {DateTime? now}) {
    _issued.remove(id);
    return next(id, onServer, now: now);
  }

  static DateTime _toMillis(DateTime value) =>
      DateTime.fromMillisecondsSinceEpoch(value.millisecondsSinceEpoch);
}
