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

  static final _timeOnly = RegExp(
    r'\b\d{1,2}(?::\d{2}|h\d{0,2})\b',
    caseSensitive: false,
  );

  /// `true` khi mọi ngày/giờ trong [output] đều có trong [source].
  static bool isGrounded(String output, String source) =>
      unmatchedTokens(output, source).isEmpty;

  /// Các mốc ngày/giờ trong [output] không có trong [source].
  static List<String> unmatchedTokens(String output, String source) {
    final normalizedSource = _normalize(source);
    final sourceTimes = {
      for (final match in _timeOnly.allMatches(source))
        _canonicalTime(match.group(0)!),
    };
    return [
      for (final match in _dateOrTime.allMatches(output))
        if (!_isKnown(match.group(0)!, normalizedSource, sourceTimes))
          match.group(0)!,
    ];
  }

  /// Từ phổ biến không mang thông tin, không cần có trong nguồn.
  static const _commonWords = {
    'được',
    'trong',
    'nhưng',
    'hãy',
    'cần',
    'bạn',
    'này',
    'đang',
    'cho',
    'các',
    'những',
    'rằng',
    'với',
    'đến',
    'từ',
    'về',
    'để',
    'sẽ',
    'thì',
    'khi',
    'nếu',
    'đã',
    'còn',
    'cũng',
    'như',
    'một',
    'hoặc',
    'bị',
    'tóm',
    'tắt',
    'thông',
    'báo',
    'email',
  };

  static final _word = RegExp(r'\p{L}+', unicode: true);

  /// `true` khi mọi từ có nghĩa (từ 4 chữ cái trở lên, không phải từ phổ biến)
  /// trong [output] đều xuất hiện trong [source]. Bắt được câu bịa chủ đề mới
  /// mà không có ngày giờ để kiểm tra.
  static bool hasOnlySourceWords(String output, String source) =>
      unknownWords(output, source).isEmpty;

  /// Các từ có nghĩa trong [output] không có trong [source].
  static List<String> unknownWords(String output, String source) {
    final sourceWords = {
      for (final match in _word.allMatches(source.toLowerCase()))
        match.group(0)!,
    };
    return [
      for (final match in _word.allMatches(output.toLowerCase()))
        if (match.group(0)!.length >= 4 &&
            !_commonWords.contains(match.group(0)!) &&
            !sourceWords.contains(match.group(0)!))
          match.group(0)!,
    ];
  }

  /// Giờ được so theo dạng chuẩn để `15h` và `15:00` là một. Ngày vẫn so nguyên văn.
  static bool _isKnown(
    String token,
    String normalizedSource,
    Set<String> sourceTimes,
  ) {
    if (_timeOnly.hasMatch(token)) {
      return sourceTimes.contains(_canonicalTime(token));
    }
    return normalizedSource.contains(_normalize(token));
  }

  /// `9h`, `9h30`, `9:30` → `HH:mm`.
  static String _canonicalTime(String token) {
    final match = RegExp(
      r'^(\d{1,2})(?::(\d{2})|h(\d{2})?)$',
      caseSensitive: false,
    ).firstMatch(_normalize(token));
    if (match == null) {
      return _normalize(token);
    }
    final hour = match.group(1)!.padLeft(2, '0');
    final minute = (match.group(2) ?? match.group(3) ?? '00').padLeft(2, '0');
    return '$hour:$minute';
  }

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), '');
}
