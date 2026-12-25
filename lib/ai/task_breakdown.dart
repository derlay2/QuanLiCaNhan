import '../utils/vietnamese_text.dart';
import 'llm_guard.dart';

/// Nhờ mô hình ngôn ngữ trên máy chia một việc lớn thành các bước nhỏ. Đây là
/// việc luật không làm được. Mô hình chỉ gợi ý: người dùng chọn bước nào thì
/// bước đó mới được thêm.
class TaskBreakdown {
  TaskBreakdown._();

  static const maxSteps = 6;

  static const instruction =
      'Bạn giúp người dùng chia một công việc lớn thành các bước nhỏ, theo thứ '
      'tự nên làm. Chỉ trả lời bằng tiếng Việt. Viết từ 3 đến 6 dòng, mỗi dòng '
      'một bước, bắt đầu bằng động từ, không quá 10 từ. Không ghi ngày giờ, số '
      'tiền hay tên người. Không mở đầu, không giải thích thêm.';

  /// Thấp để mô hình nhỏ bớt viết câu lạ.
  static const temperature = 0.2;

  /// Ví dụ mẫu: mô hình nhỏ bắt chước tốt hơn nhiều so với chỉ nghe dặn. Chọn
  /// việc hiếm gặp, vì mô hình hay chép nguyên bước của ví dụ có tên gần giống.
  static const _examples = {
    'Trồng rau trên ban công': [
      'Chọn loại rau dễ trồng',
      'Mua chậu, đất và hạt giống',
      'Gieo hạt và tưới nước',
      'Đặt chậu ở chỗ có nắng',
    ],
    'Sửa chiếc xe đạp cũ': [
      'Kiểm tra lốp, phanh và xích',
      'Ghi lại bộ phận bị hỏng',
      'Mua phụ tùng thay thế',
      'Thay phụ tùng rồi chạy thử',
    ],
  };

  static String promptFor(String title, String note) {
    final buffer = StringBuffer();
    for (final example in _examples.entries) {
      buffer.write('Công việc: ${example.key}\nCác bước:\n');
      for (final step in example.value) {
        buffer.write('- $step\n');
      }
      buffer.write('\n');
    }
    final detail = note.trim().isEmpty ? '' : ' (${note.trim()})';
    return '${buffer}Công việc: $title$detail\nCác bước:';
  }

  /// Dấu đầu dòng mà mô hình hay viết: "- ", "1. ", "-> Bước 1: ", '"Bước 1": '.
  static final _marker = RegExp(
    r'''^[\s\-–—>*•+"'“”]*(?:(?:bước\s*)?\d+["'”]?\s*[.):\-]\s*)?''',
    caseSensitive: false,
  );

  /// Mô hình hay tự đặt thời hạn ở đầu bước: "Trong 2 tuần, thiết kế giao diện".
  /// Bỏ phần tự đặt, giữ phần việc.
  static final _madeUpSpan = RegExp(
    r'^trong (?:khoảng |vòng )?\d+ (?:giờ|ngày|tuần|tháng)[^,]{0,25},\s*',
    caseSensitive: false,
  );

  static final _otherScript = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Hangul}\p{Script=Cyrillic}\p{Script=Thai}]',
    unicode: true,
  );

  /// Lọc đầu ra của mô hình. Bỏ dòng lạ chữ, quá dài, lặp, chỉ chép lại tên việc
  /// hoặc có con số không nằm trong việc gốc. Dưới 2 bước thì coi như thất bại.
  static List<String> parse(
    String raw, {
    required String title,
    String note = '',
  }) {
    final source = '$title\n$note';
    // Bước chép nguyên từ ví dụ mẫu cũng bỏ.
    final seen = {
      foldVietnamese(title),
      for (final step in _examples.values.expand((s) => s))
        foldVietnamese(step),
    };
    final steps = <String>[];
    for (final line in raw.split('\n')) {
      // Dòng tiêu đề của mô hình, không phải một bước.
      if (line.trimLeft().startsWith('#')) {
        continue;
      }
      final text = line
          .replaceFirst(_marker, '')
          .replaceFirst(_madeUpSpan, '')
          .replaceAll('**', '')
          .replaceFirst(RegExp(r'[\s.;,]+$'), '')
          .trim();
      if (text.length < 4 ||
          text.length > 80 ||
          text.endsWith(':') ||
          _otherScript.hasMatch(text) ||
          !LlmGuard.isGrounded(text, source) ||
          !seen.add(foldVietnamese(text))) {
        continue;
      }
      steps.add(text[0].toUpperCase() + text.substring(1));
      if (steps.length == maxSteps) {
        break;
      }
    }
    return steps.length < 2 ? const [] : steps;
  }
}
