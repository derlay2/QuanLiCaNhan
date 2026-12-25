import 'vietnamese_text.dart';

/// Phân biệt từ khẩn thật ("việc gấp") với từ trùng chữ ("gấp quần áo",
/// "gap khach hang" gõ không dấu) và với câu phủ định ("không gấp").
class UrgencyWords {
  UrgencyWords._();

  static const _start = r'(?<![\p{L}\p{N}])';
  static const _end = r'(?![\p{L}\p{N}])';

  /// "gấp quần áo", "gấp đôi": gấp là động từ hoặc phép nhân.
  static final _foldingAfter = RegExp(
    '^\\s+(?:quần|quan|áo|ao|chăn|chan|mền|men|khăn|khan|giấy|giay|đồ|'
    'vải|vai|hộp|hop|đôi|doi|ba|bốn|năm|mười|\\d+)$_end',
    unicode: true,
  );

  /// Chữ "gap" không dấu thường là "gặp". Chỉ coi là "gấp" khi ngữ cảnh rõ.
  static final _plainGapBefore = RegExp(
    '$_start(?:rất|rat|khá|kha|việc|viec|cần|can|đang|dang|nhưng|nhung|'
    'không|khong)\\s+\$',
    unicode: true,
  );
  static final _plainGapAfter = RegExp(
    r'^\s*(?:$|[,.;:!])|^\s+(?:lắm|lam|quá|qua)(?![\p{L}\p{N}])',
    unicode: true,
  );

  /// "ngay cạnh", "ngay sau khi", "ngay thẳng" không phải làm ngay.
  static final _placeAfterNgay = RegExp(
    '^\\s+(?:thẳng|cạnh|gần|sau|trước|ngắn|tại|bên|cả|khi|từ|ngắn|đầu|dưới|'
    'trên|ở)$_end',
    unicode: true,
  );

  // Giữa từ phủ định và từ khẩn chỉ được có vài từ đệm và không có dấu câu:
  // "không cần làm ngay" là phủ định, còn "chưa xong, làm ngay" thì không.
  static final _negationBefore = RegExp(
    '$_start(?:không|khong|chưa|chua|đừng|dung|chẳng|chang|chả|cha)\\s+'
    '(?:(?:cần|can|phải|phai|có|co|gì|gi|quá|qua|thật|that|làm|lam|xử|xu|'
    'lý|ly|việc|viec|là|la|hề|he|đến|den|mức|muc)\\s+){0,4}\$',
    unicode: true,
  );

  static final _keyword = RegExp(
    '$_start(?:gấp|gap|quan trọng|quan trong|khẩn cấp|khan cap|khẩn|'
    'hỏa tốc|hoa toc|ngay lập tức|ngay lap tuc|làm ngay|lam ngay|ngay|'
    'hôm nay|hom nay|ưu tiên(?! thấp| vừa| trung bình)|'
    'uu tien(?! thap| vua| trung binh))$_end',
    unicode: true,
  );

  /// `true` khi "gấp"/"gap" ở vị trí này mang nghĩa khẩn. [text] viết thường.
  static bool isUrgentGap(String text, int start, int end) {
    final after = text.substring(end);
    if (_foldingAfter.hasMatch(after)) {
      return false;
    }
    return text.substring(start, end) != 'gap' ||
        _plainGapBefore.hasMatch(text.substring(0, start)) ||
        _plainGapAfter.hasMatch(after);
  }

  static bool isNegated(String text, int start) =>
      _negationBefore.hasMatch(text.substring(0, start));

  /// Tên việc có nói rõ là khẩn hay không.
  static bool hasUrgentWord(String title) {
    final text = title.toLowerCase();
    final accented = hasVietnameseMarks(title);
    for (final match in _keyword.allMatches(text)) {
      final word = match.group(0)!;
      if (word == 'gấp' || word == 'gap') {
        if (!isUrgentGap(text, match.start, match.end)) {
          continue;
        }
      } else if (word == 'ngay') {
        // Gõ không dấu thì "ngay" thường là "ngày".
        if (!accented || _placeAfterNgay.hasMatch(text.substring(match.end))) {
          continue;
        }
      }
      if (!isNegated(text, match.start)) {
        return true;
      }
    }
    return false;
  }
}
