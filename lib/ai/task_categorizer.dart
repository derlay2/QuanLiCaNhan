import '../utils/vietnamese_text.dart';
import 'personal_head.dart';
import 'personal_memory.dart';
import 'sentence_model.dart';

/// Tự chọn danh mục (thẻ) của công việc từ nội dung: điều người dùng đã sửa
/// trước, rồi tới từ khóa, cuối cùng là mạng nơ-ron trên máy.
///
/// Trả về `null` khi cả hai đều không chắc, để người dùng giữ mặc định.
/// Cụm nhiều từ thắng cụm ít từ ("học bơi" thắng "học"); bằng nhau thì nhóm
/// đứng trước thắng.
class TaskCategorizer {
  TaskCategorizer._();

  static const _rules = <(String, List<String>)>[
    (
      'health',
      [
        'thuốc',
        'khám',
        'bác sĩ',
        'bệnh viện',
        'xét nghiệm',
        'tập thể dục',
        'thể thao',
        'gym',
        'yoga',
        'chạy bộ',
        'bơi',
        'học bơi',
        'sức khỏe',
        'nhà thuốc',
      ],
    ),
    (
      'study',
      [
        'học',
        'bài tập',
        'ôn thi',
        'thi',
        'kiểm tra',
        'lớp học',
        'bài giảng',
        'luyện',
        'tiếng anh',
      ],
    ),
    (
      'work',
      [
        'báo cáo',
        'họp',
        'nộp',
        'khách',
        'dự án',
        'email',
        'hợp đồng',
        'công việc',
        'đồng nghiệp',
        'sếp',
        'biên bản',
        'báo giá',
        'deadline',
        'thi công',
      ],
    ),
    (
      'personal',
      [
        'mua',
        'mẹ',
        'gia đình',
        'bạn bè',
        'nấu ăn',
        'đám cưới',
        'hẹn',
        'sinh nhật',
        'phụ huynh',
      ],
    ),
  ];

  /// Danh mục gợi ý cho [text], hoặc `null` nếu không đoán được.
  static String? suggest(String text) =>
      PersonalMemory.correction(PersonalMemory.taskHead, text) ??
      Personalizer.taskCategory(text, before: _builtIn) ??
      _builtIn(text);

  static String? _builtIn(String text) {
    final words = VietnameseWords(text);
    String? best;
    var bestLength = 0;
    for (final (categoryId, keywords) in _rules) {
      for (final keyword in keywords) {
        final length = keyword.split(' ').length;
        if (length > bestLength && words.contains(keyword)) {
          best = categoryId;
          bestLength = length;
        }
      }
    }
    return best ?? SentenceModel.taskCategory(text);
  }
}
