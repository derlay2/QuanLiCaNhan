import '../utils/vietnamese_number.dart';

/// Kiểm tra đầu ra của model trên máy có bám dữ liệu nguồn không.
///
/// Model nhỏ hay bịa ngày giờ, số tiền và số lượng. Mọi con số trong đầu ra
/// phải có trong nguồn, so theo nguyên cụm: "1/2" không khớp với "21/2".
/// Số viết bằng chữ được đổi ra số; tiền chỉ khớp với tiền, "3 việc" không khớp
/// với "3 ngày". Trạng thái ("đã xong", "dời"), cách nói thời gian ("tuần sau")
/// và tên riêng cũng phải có trong nguồn. Có một chỗ lạ là coi cả câu không đáng
/// tin (fail-closed).
///
/// Chưa bắt được: tên riêng viết thường hoặc đứng đầu câu, và câu sai mà chỉ
/// dùng từ có trong nguồn (ví dụ gán đúng con số cho sai việc).
class LlmGuard {
  const LlmGuard._();

  /// `true` khi mọi con số và trạng thái trong [output] đều có trong [source].
  static bool isGrounded(String output, String source) =>
      unmatchedTokens(output, source).isEmpty;

  /// Các cụm trong [output] không có trong [source].
  static List<String> unmatchedTokens(String output, String source) {
    final known = _scan(source).toList();
    final sourceText = _unify(source.toLowerCase());
    final sourceWords = {
      for (final match in _word.allMatches(sourceText)) match.group(0)!,
    };
    return [
      for (final fact in _scan(output))
        if (!known.any(fact.isSupportedBy)) fact.raw,
      for (final match in _status.allMatches(output.toLowerCase()))
        if (!sourceText.contains(_unify(match.group(1) ?? match.group(2)!)))
          match.group(0)!,
      for (final match in _relativeTime.allMatches(output.toLowerCase()))
        if (!sourceText.contains(_unify(match.group(0)!))) match.group(0)!,
      for (final match in _properName.allMatches(output))
        if (!sourceWords.contains(match.group(0)!.toLowerCase()) &&
            !_labels.contains(match.group(0)!.toLowerCase()))
          match.group(0)!,
    ];
  }

  static final _relativeTime = RegExp(
    r'(?<!\p{L})(?:hôm (?:nay|qua|kia)|ngày (?:mai|kia|mốt)|'
    r'(?:tuần|tháng|năm) (?:này|nay|sau|tới|trước|ngoái)|chủ nhật|'
    r'thứ (?:[2-7]|hai|ba|tư|năm|sáu|bảy))(?![\p{L}\p{N}])',
    unicode: true,
  );

  /// Chữ viết hoa giữa câu. Đầu câu, sau dấu hai chấm hoặc sau dấu mở ngoặc thì
  /// chữ hoa không nói lên điều gì.
  static final _properName = RegExp(
    r'(?<=[\p{L}\p{N},)]\s)\p{Lu}[\p{L}]+',
    unicode: true,
  );

  /// Nhãn của app, không phải tên riêng.
  static const _labels = {
    'bmi', 'email', 'gmail', 'zalo', 'internet', 'cao', 'vừa', 'thấp', //
    'thứ', 'chủ', 'hai', 'ba', 'tư', 'năm', 'sáu', 'bảy', 'nhật',
  };

  /// Chỉ kiểm tra giờ, dùng cho mốc ISO do model sinh ra khi thêm hoặc dời việc.
  static bool hasKnownTimes(String output, String source) {
    final known = _scan(source).toList();
    return _scan(output)
        .where((fact) => fact.kind == _Kind.time)
        .every((fact) => known.any(fact.isSupportedBy));
  }

  static String _unify(String text) => text
      .replaceAll('huỷ', 'hủy')
      .replaceAll('tuần tới', 'tuần sau')
      .replaceAll('tháng tới', 'tháng sau')
      .replaceAll('năm ngoái', 'năm trước');

  static final _status = RegExp(
    r'(?<!\p{L})(?:đã|bị|được)(?:\s+(?:bị|được))?\s+'
    r'(hủy|huỷ|hoãn|dời|xóa|hoàn thành|xong|thanh toán)(?!\p{L})'
    // Đổi lịch thì chỉ cần nhắc tới là phải có trong nguồn.
    r'|(?<!\p{L})(hủy|huỷ|hoãn|dời|lùi lịch|chuyển sang)(?!\p{L})',
    unicode: true,
  );

  static const _nouns =
      'việc|ngày|tuần|tháng|năm|buổi|khoản|lần|phút|tiếng|người';

  static const _spelledDigits = {
    'một': 1,
    'mốt': 1,
    'hai': 2,
    'ba': 3,
    'bốn': 4,
    'tư': 4,
    'năm': 5,
    'lăm': 5,
    'sáu': 6,
    'bảy': 7,
    'tám': 8,
    'chín': 9,
  };

  static final _digit = _spelledDigits.keys.join('|');

  /// "ba việc", "hai giờ", "hai mươi lăm phút" -> "3 việc", "2 giờ", "25 phút".
  /// Chỉ đổi khi ngay sau là danh từ đếm được, để "năm nay", "một số" giữ nguyên.
  static final _spelledCount = RegExp(
    '(?<![\\p{L}\\p{N}])(?<!thứ )'
    '(?:(?<tens>$_digit)\\s+mươi(?:\\s+(?<unit>$_digit))?'
    '|(?<ten>mười)(?:\\s+(?<teen>$_digit))?|(?<single>$_digit))'
    r'(?=\s+(?:công\s+)?(?:việc|ngày|tuần|buổi|khoản|lần|phút|tiếng|người|giờ)(?!\p{L}))',
    caseSensitive: false,
    unicode: true,
  );

  static String _withDigits(String text) =>
      replaceSpelledMoney(text).replaceAllMapped(
        _spelledCount,
        (match) => '${_spelledValue(match as RegExpMatch)}',
      );

  static int _spelledValue(RegExpMatch match) {
    int of(String name) =>
        _spelledDigits[match.namedGroup(name)?.toLowerCase()] ?? 0;
    return of('tens') * 10 +
        of('unit') +
        (match.namedGroup('ten') == null ? 0 : 10) +
        of('teen') +
        of('single');
  }

  static final _fact = RegExp(
    r'(?<![\d/])(?:'
    // Ngày: "ngày 5 tháng 1", "21/2/2027", "ngày 5".
    r'(?:ngày\s+)?(?<d1>\d{1,2})\s+tháng\s+(?<m1>\d{1,2})(?:\s+năm\s+(?<y1>\d{4}))?'
    r'|(?:ngày\s+)?(?<d2>\d{1,2})/(?<m2>\d{1,2})(?:/(?<y2>\d{4}|\d{2}))?(?![\d/])'
    r'|ngày\s+(?<d3>\d{1,2})(?![\d/])'
    // Giờ: "9h", "9h30", "9:30", "3 giờ rưỡi chiều".
    r'|(?<h>\d{1,2})(?::(?<n1>\d{2})|h(?<n2>\d{2})?|\s*giờ(?:\s+(?<n3>\d{1,2}|rưỡi))?)'
    r'(?![\p{L}\p{N}])(?:\s+(?<p>sáng|trưa|chiều|tối|đêm)(?!\p{L}))?'
    // Tiền.
    r'|(?<money>\d+(?:[.,]\d+)*)\s*(?<unit>k|nghìn|ngàn|triệu|tr|tỷ|tỉ|đồng|vnđ|vnd|đ)(?!\p{L})'
    // Số còn lại.
    r'|(?<number>\d+(?:[.,]\d+)*)(?:\s+(?:công\s+)?(?<noun>'
    '$_nouns'
    r')(?!\p{L}))?'
    r')',
    caseSensitive: false,
    unicode: true,
  );

  /// Số thứ tự đầu dòng ("1. ...") không phải dữ kiện.
  static final _listMarker = RegExp(r'^\s*\d{1,2}[.)]\s+', multiLine: true);

  static Iterable<_FactToken> _scan(String text) sync* {
    for (final match in _fact.allMatches(
      _withDigits(text.replaceAll(_listMarker, '')),
    )) {
      final raw = match.group(0)!;
      String? group(String name) => match.namedGroup(name);

      final day = group('d1') ?? group('d2') ?? group('d3');
      if (day != null) {
        final month = group('m1') ?? group('m2');
        final year = group('y1') ?? group('y2');
        yield _FactToken(
          raw,
          _Kind.date,
          day: int.parse(day),
          month: month == null ? null : int.parse(month),
          year: year == null
              ? null
              : int.parse(year) + (year.length == 2 ? 2000 : 0),
        );
        continue;
      }
      if (group('h') != null) {
        final hour = int.parse(group('h')!);
        final minuteText = group('n1') ?? group('n2') ?? group('n3') ?? '0';
        final minute = minuteText.toLowerCase() == 'rưỡi'
            ? 30
            : int.parse(minuteText);
        final period = group('p')?.toLowerCase();
        final isLate = switch (period) {
          'chiều' || 'tối' => hour < 12,
          'đêm' => hour >= 7 && hour < 12,
          'trưa' => hour <= 2,
          _ => false,
        };
        yield _FactToken(
          raw,
          _Kind.time,
          spokenMinutes: hour * 60 + minute,
          minutes: (isLate ? hour + 12 : hour) * 60 + minute,
        );
        continue;
      }
      final money = group('money');
      yield _FactToken(
        raw,
        money == null ? _Kind.number : _Kind.money,
        value: _valueOf(money ?? group('number')!, group('unit')),
        noun: group('noun')?.toLowerCase(),
      );
    }
  }

  static double _valueOf(String number, String? unit) {
    final isGrouped = RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(number);
    final value = isGrouped
        ? double.parse(number.replaceAll(RegExp('[.,]'), ''))
        : double.tryParse(number.replaceAll(',', '.')) ??
              double.parse(number.replaceAll(RegExp('[.,]'), ''));
    return value *
        switch (unit?.toLowerCase()) {
          'k' || 'nghìn' || 'ngàn' => 1000,
          'tr' || 'triệu' => 1000000,
          'tỷ' || 'tỉ' => 1000000000,
          _ => 1,
        };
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
}

enum _Kind { date, time, money, number }

class _FactToken {
  const _FactToken(
    this.raw,
    this.kind, {
    this.day,
    this.month,
    this.year,
    this.minutes = 0,
    this.spokenMinutes = 0,
    this.value = 0,
    this.noun,
  });

  final String raw;
  final _Kind kind;
  final int? day;
  final int? month;
  final int? year;

  /// Số phút từ 0 giờ, đã tính buổi: "3 giờ chiều" là 15:00.
  final int minutes;

  /// Số phút đúng như viết: "3 giờ chiều" là 3:00.
  final int spokenMinutes;
  final double value;

  /// Danh từ được đếm: "việc" trong "3 việc".
  final String? noun;

  bool isSupportedBy(_FactToken source) {
    switch (kind) {
      case _Kind.date:
        return source.kind == _Kind.date &&
            source.day == day &&
            (month == null || source.month == month) &&
            (year == null || source.year == null || source.year == year);
      case _Kind.time:
        return source.kind == _Kind.time &&
            (minutes == source.minutes ||
                // Câu trả lời không nói buổi: khớp với giờ như trong nguồn.
                (minutes == spokenMinutes && minutes == source.spokenMinutes));
      case _Kind.money:
      case _Kind.number:
        if (source.value != value) {
          return false;
        }
        if (source.kind == kind) {
          return noun == null || source.noun == null || noun == source.noun;
        }
        // "3 đồng" không lấy từ "3 việc", còn "35000" và "35.000 đ" là một.
        return (source.kind == _Kind.money || source.kind == _Kind.number) &&
            value >= 1000 &&
            noun == null &&
            source.noun == null;
    }
  }
}
