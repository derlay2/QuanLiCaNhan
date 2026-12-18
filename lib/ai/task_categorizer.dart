import '../utils/vietnamese_text.dart';

/// Tự chọn danh mục (thẻ) của công việc từ nội dung, bằng từ khóa trên máy.
///
/// Trả về `null` khi không có từ khóa nào khớp, để người dùng giữ mặc định.
/// Các nhóm được xét theo thứ tự: nhóm đứng trước thắng khi câu khớp nhiều nhóm.
class TaskCategorizer {
  TaskCategorizer._();

  static const _rules = <(String, List<String>)>[
    (
      'health',
      [
        'thuoc',
        'kham',
        'bac si',
        'benh vien',
        'xet nghiem',
        'tap the duc',
        'gym',
        'chay bo',
        'suc khoe',
        'nha thuoc',
      ],
    ),
    (
      'study',
      [
        'hoc',
        'bai tap',
        'on thi',
        'thi',
        'kiem tra',
        'lop hoc',
        'bai giang',
        'luyen',
        'tieng anh',
      ],
    ),
    (
      'work',
      [
        'bao cao',
        'hop',
        'nop',
        'khach',
        'du an',
        'email',
        'hop dong',
        'cong viec',
        'dong nghiep',
        'sep',
        'bien ban',
        'bao gia',
        'deadline',
      ],
    ),
    (
      'personal',
      [
        'mua',
        'me',
        'gia dinh',
        'ban be',
        'nau an',
        'dam cuoi',
        'hen',
        'sinh nhat',
      ],
    ),
  ];

  /// Danh mục gợi ý cho [text], hoặc `null` nếu không đoán được.
  static String? suggest(String text) {
    final folded = foldVietnamese(text).toLowerCase();
    for (final (categoryId, keywords) in _rules) {
      for (final keyword in keywords) {
        if (_wordPattern(keyword).hasMatch(folded)) {
          return categoryId;
        }
      }
    }
    return null;
  }

  /// Khớp cả cụm từ, chỉ khi đứng riêng (không khớp giữa một từ khác).
  static RegExp _wordPattern(String keyword) =>
      RegExp('(?<![a-z])${RegExp.escape(keyword)}(?![a-z])');
}
