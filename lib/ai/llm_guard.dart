/// Kiểm tra đầu ra của model trên máy có bám dữ liệu nguồn không.
///
/// Model nhỏ hay bịa ngày giờ. Hàm này chỉ kiểm tra ngày (dd/MM, dd/MM/yyyy)
/// và giờ (HH:mm, 9h, 9h30): mỗi mốc thời gian trong đầu ra phải xuất hiện
/// trong nguồn. Nếu có mốc lạ thì coi là không đáng tin (fail-closed).
class LlmGuard {
  const LlmGuard._();

  static final _dateOrTime = RegExp(
    r'\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b|\b\d{1,2}(?::\d{2}|h\d{0,2})\b',
    caseSensitive: false,
  );

  /// `true` khi mọi ngày/giờ trong [output] đều có trong [source].
  static bool isGrounded(String output, String source) {
    final normalizedSource = _normalize(source);
    for (final match in _dateOrTime.allMatches(output)) {
      final token = _normalize(match.group(0)!);
      if (!normalizedSource.contains(token)) {
        return false;
      }
    }
    return true;
  }

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), '');
}
