import 'vietnamese_text.dart';

/// Đổi số tiền viết bằng chữ thành chữ số: "hai mươi nghìn gửi xe" ->
/// "20000đ gửi xe", "một triệu hai" -> "1200000đ".
///
/// Chỉ đổi cụm có "nghìn", "triệu" hoặc "tỷ", để "ba người", "năm ngoái"
/// không bị coi là tiền.
String replaceSpelledMoney(String text) {
  final tokens = RegExp(
    r'[\p{L}\p{N}]+',
    unicode: true,
  ).allMatches(text).toList();
  final buffer = StringBuffer();
  var copied = 0;
  var index = 0;
  while (index < tokens.length) {
    final run = _readRun(text, tokens, index);
    if (run == null) {
      index++;
      continue;
    }
    buffer
      ..write(text.substring(copied, tokens[index].start))
      ..write('${run.value}đ');
    copied = tokens[run.last].end;
    index = run.last + 1;
  }
  buffer.write(text.substring(copied));
  return buffer.toString();
}

const _digits = {
  'một': 1,
  'mốt': 1,
  'hai': 2,
  'ba': 3,
  'bốn': 4,
  'tư': 4,
  'năm': 5,
  'lăm': 5,
  'nhăm': 5,
  'sáu': 6,
  'bảy': 7,
  'bẩy': 7,
  'tám': 8,
  'chín': 9,
};
const _scales = {
  'nghìn': 1000,
  'ngàn': 1000,
  'triệu': 1000000,
  'tỷ': 1000000000,
  'tỉ': 1000000000,
};

T? _lookup<T>(Map<String, T> table, String word) {
  final exact = table[word];
  if (exact != null || foldVietnamese(word) != word) {
    return exact;
  }
  for (final entry in table.entries) {
    if (foldVietnamese(entry.key) == word) {
      return entry.value;
    }
  }
  return null;
}

bool _is(String word, String expected) =>
    word == expected || word == foldVietnamese(expected);

({int value, int last})? _readRun(
  String text,
  List<RegExpMatch> tokens,
  int start,
) {
  // "2,5 triệu": phần thập phân do bộ đọc chữ số xử lý.
  if (RegExp(r'\d[.,]$').hasMatch(text.substring(0, tokens[start].start))) {
    return null;
  }

  var total = 0;
  var hundreds = 0;
  int? pending;
  int? scale;
  var scaleCount = 0;
  var spelled = false;
  ({int value, int last})? best;

  for (var i = start; i < tokens.length; i++) {
    if (i > start &&
        text.substring(tokens[i - 1].end, tokens[i].start).trim().isNotEmpty) {
      break;
    }
    final word = tokens[i].group(0)!.toLowerCase();
    final typed = RegExp(r'^\d{1,3}$').hasMatch(word) ? int.parse(word) : null;
    final digit = typed ?? _lookup(_digits, word);
    final unit = _lookup(_scales, word);

    if (digit != null && pending == null) {
      pending = digit;
      spelled |= typed == null;
      // "một triệu hai" cuối câu là 1,2 triệu.
      final ends = text.substring(tokens[i].end).trimLeft();
      if (scale == 1000000 &&
          hundreds == 0 &&
          typed == null &&
          (ends.isEmpty || RegExp(r'^[,.;]').hasMatch(ends))) {
        best = (value: total + digit * scale! ~/ 10, last: i);
      }
    } else if (_is(word, 'mười') && pending == null) {
      hundreds += 10;
      spelled = true;
    } else if ((_is(word, 'mươi') || _is(word, 'chục')) && pending != null) {
      hundreds += pending * 10;
      pending = null;
      spelled = true;
    } else if (_is(word, 'trăm') && pending != null) {
      hundreds += pending * 100;
      pending = null;
      spelled = true;
    } else if ((_is(word, 'lẻ') || _is(word, 'linh')) && hundreds > 0) {
      continue;
    } else if (_is(word, 'rưỡi') && pending == null) {
      spelled = true;
      if (hundreds == 0 && scale != null) {
        total += scale ~/ 2;
        best = (value: total, last: i);
        break;
      }
      if (hundreds == 0 || hundreds % 100 != 0) {
        break;
      }
      hundreds += 50;
    } else if (unit != null && (hundreds > 0 || pending != null)) {
      if (scale != null && unit >= scale) {
        break;
      }
      total += (hundreds + (pending ?? 0)) * unit;
      hundreds = 0;
      pending = null;
      scale = unit;
      scaleCount++;
      if (spelled || scaleCount > 1) {
        best = (value: total, last: i);
      }
    } else {
      break;
    }
  }
  return best;
}
