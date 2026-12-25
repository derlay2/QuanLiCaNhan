/// Chuyển chuỗi tiếng Việt về chữ thường, không dấu, để so khớp từ khóa.
String foldVietnamese(String value) {
  const from =
      'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợ'
      'ùúủũụưừứửữựỳýỷỹỵđ';
  const to =
      'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooo'
      'uuuuuuuuuuuyyyyyd';
  final buffer = StringBuffer();
  for (final char in value.toLowerCase().split('')) {
    final index = from.indexOf(char);
    buffer.write(index == -1 ? char : to[index]);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Câu có dùng dấu tiếng Việt hay không.
bool hasVietnameseMarks(String value) =>
    foldVietnamese(value) !=
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Các từ của một câu, để tìm cụm từ mà vẫn tôn trọng dấu.
///
/// Từ gõ có dấu phải khớp đúng dấu: "chị" không phải "chi", "tạp" không phải
/// "tập". Từ gõ không dấu mới được so ở dạng bỏ dấu.
class VietnameseWords {
  VietnameseWords(String text)
    : words = [
        for (final match in _word.allMatches(text.toLowerCase()))
          match.group(0)!,
      ];

  static final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  final List<String> words;

  static bool _matches(String typed, String expected) =>
      typed == expected ||
      (foldVietnamese(typed) == typed && typed == foldVietnamese(expected));

  /// Vị trí từ đầu tiên của [phrase] (viết có dấu), -1 nếu không có.
  int indexOf(String phrase) {
    final parts = phrase.split(' ');
    for (var i = 0; i + parts.length <= words.length; i++) {
      var j = 0;
      while (j < parts.length && _matches(words[i + j], parts[j])) {
        j++;
      }
      if (j == parts.length) {
        return i;
      }
    }
    return -1;
  }

  bool contains(String phrase) => indexOf(phrase) != -1;

  bool containsAny(Iterable<String> phrases) => phrases.any(contains);
}
