import '../models/task_model.dart';
import '../utils/vietnamese_text.dart';
import 'task_advisor.dart';

/// Chọn đúng dữ liệu liên quan đến câu hỏi trước khi gửi cho model nhỏ.
///
/// Model nhỏ dễ lạc khi prompt dài, nên chỉ đưa vào những việc khớp từ khóa,
/// khớp khung thời gian được hỏi, và chỉ đưa chi tiêu/sức khỏe khi câu hỏi nhắc tới.
class ContextSelector {
  ContextSelector._();

  /// Số việc tối đa đưa vào prompt.
  static const maxTasks = 8;

  /// Khi không khớp gì, đưa các việc ưu tiên nhất để model vẫn có ngữ cảnh.
  static const fallbackTasks = 5;

  static const _stopWords = {
    'the',
    'nao',
    'bao',
    'nhieu',
    'gi',
    'cua',
    'toi',
    'ban',
    'cho',
    'co',
    'nhat',
    'truoc',
    'nen',
    'lam',
    'viec',
    'cong',
    'nhac',
    'hom',
    'nay',
    'mai',
    'tuan',
    'sau',
    'khi',
    'duoc',
    'trong',
    'thang',
    'cac',
    'nhung',
    'cach',
    'mot',
    'hay',
    'vay',
    'thi',
    'day',
    'cai',
    // Từ chỉ thời gian: đã xử lý riêng theo khung ngày, không dùng để khớp tên.
    'han',
    'qua',
    'tre',
    'ngay',
    'lich',
    'khong',
  };

  static const _financeWords = [
    'chi',
    'tieu',
    'ngan sach',
    'thu nhap',
    'tien',
    'con lai',
    'chi phi',
  ];

  static const _healthWords = [
    'bmi',
    'tap',
    'luyen',
    'suc khoe',
    'can nang',
    'chieu cao',
    'calo',
    'chi so co the',
  ];

  /// Việc chưa xong liên quan đến [question], xếp theo thứ tự ưu tiên của app.
  static List<TaskModel> relevantTasks(
    String question,
    List<TaskModel> tasks, {
    required DateTime now,
  }) {
    final ranked = TaskAdvisor.rank(tasks);
    final words = keywords(question);
    final text = normalize(question);
    final picked = <TaskModel>{};

    final padded = ' $text ';
    for (final task in ranked) {
      // Khớp cả tên việc đầy đủ, vì có từ trong tên (như "chợ") không được coi là từ khóa.
      final fullName = ' ${normalize(task.title)} ';
      if (keywords(task.title).intersection(words).isNotEmpty ||
          (fullName.trim().isNotEmpty && padded.contains(fullName))) {
        picked.add(task);
      }
    }

    final tomorrow = _dayOf(now).add(const Duration(days: 1));
    final weekEnd = _dayOf(now).add(const Duration(days: 7));
    for (final task in ranked) {
      final due = task.dueDate;
      if (due == null) {
        continue;
      }
      if (_has(text, const ['qua han', 'tre han', 'bi tre', 'tre']) &&
          due.isBefore(now)) {
        picked.add(task);
      }
      if (_has(text, const ['hom nay']) && _sameDay(due, now)) {
        picked.add(task);
      }
      if (_has(text, const ['ngay mai', 'mai']) && _sameDay(due, tomorrow)) {
        picked.add(task);
      }
      if (_has(text, const ['tuan nay', 'tuan toi', 'tuan sau']) &&
          !due.isBefore(_dayOf(now)) &&
          due.isBefore(weekEnd)) {
        picked.add(task);
      }
    }

    if (picked.isEmpty) {
      return ranked.take(fallbackTasks).toList();
    }
    return ranked.where(picked.contains).take(maxTasks).toList();
  }

  /// Câu hỏi về chi tiêu hoặc ngân sách.
  static bool wantsFinance(String question) =>
      _has(normalize(_withoutLookalikes(question)), _financeWords);

  /// Câu hỏi về sức khỏe, tập luyện hoặc chỉ số cơ thể.
  static bool wantsHealth(String question) => _has(
    _withoutHomework(normalize(_withoutLookalikes(question))),
    _healthWords,
  );

  /// "chị", "tạp hóa", "tập tin" trùng "chi", "tập" sau khi bỏ dấu.
  static String _withoutLookalikes(String question) => question.replaceAll(
    RegExp('chị|tạp|tập tin', caseSensitive: false, unicode: true),
    ' ',
  );

  /// "bài tập" (bài làm về nhà) không phải tập luyện, nên bỏ đi trước khi tìm từ sức khỏe.
  static String _withoutHomework(String normalized) =>
      normalized.replaceAll('bai tap', ' ');

  /// Từ khóa có nghĩa trong câu (đã bỏ dấu, từ ngắn và từ phổ biến).
  static Set<String> keywords(String text) {
    return {
      for (final word in normalize(text).split(' '))
        if (word.length >= 3 && !_stopWords.contains(word)) word,
    };
  }

  /// Chữ thường, bỏ dấu, mọi ký tự không phải chữ/số đổi thành khoảng trắng.
  static String normalize(String text) => foldVietnamese(
    text,
  ).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  /// Khớp theo cụm từ nguyên, nên "chi" không khớp trong "chia".
  static bool _has(String normalized, List<String> phrases) {
    final padded = ' $normalized ';
    return phrases.any((phrase) => padded.contains(' $phrase '));
  }

  static DateTime _dayOf(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static bool _sameDay(DateTime value, DateTime day) =>
      value.year == day.year &&
      value.month == day.month &&
      value.day == day.day;
}
