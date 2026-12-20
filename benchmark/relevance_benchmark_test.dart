// Đo độ liên quan của ngữ cảnh trợ lý: 100 câu gốc × 5 kiểu viết = 500 câu.
// Chạy: flutter test benchmark/relevance_benchmark_test.dart
//
// Đo phần code chọn dữ liệu đưa cho model (ContextSelector) và cờ tài chính/sức khỏe.
// Không đo câu trả lời của model trên máy: mỗi câu mất khoảng 50 giây trên điện thoại,
// nên không chạy 500 câu ở đây.
//
// Kiểu viết:
//   0. Gốc có dấu.
//   1. Bỏ dấu.
//   2. Xóa một chữ ở giữa từ dài nhất.
//   3. Đảo hai chữ liền nhau trong từ dài nhất.
//   4. Viết hoa toàn bộ.
//
// Đáp án của mỗi câu được tính bằng luật độc lập với ContextSelector,
// ví dụ "ngày mai" là việc có hạn trong ngày hôm sau.

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/context_selector.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';
import 'package:quan_ly_ca_nhan/utils/vietnamese_text.dart';

final _now = DateTime(2026, 12, 20, 8);
final _dayStart = DateTime(2026, 12, 20);

TaskModel _t(String id, String title, DateTime? due, {bool done = false}) =>
    TaskModel(
      id: id,
      title: title,
      createdAt: DateTime(2026, 12, 1),
      dueDate: due,
      isCompleted: done,
    );

final _tasks = [
  _t('1', 'Họp nhóm', DateTime(2026, 12, 21, 10)),
  _t('2', 'Nộp báo cáo', DateTime(2026, 12, 21, 17)),
  _t('3', 'Đi chợ', DateTime(2026, 12, 20, 18)),
  _t('4', 'Gọi mẹ', null),
  _t('5', 'Đọc sách', DateTime(2026, 12, 22, 20)),
  _t('6', 'Gặp khách hàng', DateTime(2026, 12, 23, 9, 30)),
  _t('7', 'Tập gym', DateTime(2026, 12, 20, 6)),
  _t('8', 'Nộp bài tập', DateTime(2026, 12, 19, 22), done: true),
  _t('9', 'Đóng tiền điện', DateTime(2026, 12, 20, 21)),
  _t('10', 'Ôn thi giữa kỳ', DateTime(2026, 12, 21, 20)),
];

const _groupTask = 'nhắc tên việc';
const _groupDone = 'việc đã xong';
const _groupToday = 'hôm nay';
const _groupTomorrow = 'ngày mai';
const _groupOverdue = 'quá hạn';
const _groupWeek = 'tuần này';
const _groupGeneric = 'không liên quan';
const _groupFinance = 'tài chính';
const _groupHealth = 'sức khỏe';

class _Base {
  const _Base(this.question, this.group, this.gold);

  final String question;
  final String group;

  /// Tên các việc chưa xong phải được đưa vào ngữ cảnh.
  final Set<String> gold;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

Set<String> _openDatedOn(bool Function(DateTime due) test) => {
  for (final t in _tasks)
    if (!t.isCompleted && t.dueDate != null && test(t.dueDate!)) t.title,
};

List<_Base> _buildBases() {
  final bases = <_Base>[];

  // Nhắc đúng tên một việc: 9 việc chưa xong × 6 cách hỏi.
  const mentionTemplates = [
    'hủy việc {t}',
    '{t} lúc mấy?',
    'việc {t} còn không?',
    'dời {t} sang 9h mai',
    'bỏ {t} đi',
    'nhắc tôi về {t}',
  ];
  for (final task in _tasks.where((t) => !t.isCompleted)) {
    for (final template in mentionTemplates) {
      bases.add(
        _Base(
          template.replaceAll('{t}', task.title.toLowerCase()),
          _groupTask,
          {task.title},
        ),
      );
    }
  }

  // Nhắc đến việc đã xong: không được đưa vào như việc cần xử lý.
  for (final template in mentionTemplates.take(5)) {
    bases.add(
      _Base(
        template.replaceAll('{t}', 'nộp bài tập'),
        _groupDone,
        const {},
      ),
    );
  }

  // Khung thời gian: đáp án tính theo luật, không dùng ContextSelector.
  const todayQ = [
    'hôm nay có việc gì?',
    'hôm nay tôi cần làm gì?',
    'hôm nay có gì không',
    'việc hôm nay là gì?',
    'hôm nay còn việc nào chưa xong',
  ];
  final todayGold = _openDatedOn((d) => _sameDay(d, _now));
  for (final q in todayQ) {
    bases.add(_Base(q, _groupToday, todayGold));
  }

  const tomorrowQ = [
    'ngày mai có gì?',
    'mai có việc gì',
    'ngày mai tôi làm gì?',
    'việc ngày mai là gì',
    'ngày mai có những việc nào?',
  ];
  final tomorrowGold = _openDatedOn(
    (d) => _sameDay(d, _dayStart.add(const Duration(days: 1))),
  );
  for (final q in tomorrowQ) {
    bases.add(_Base(q, _groupTomorrow, tomorrowGold));
  }

  const overdueQ = [
    'việc nào quá hạn?',
    'có việc trễ hạn không',
    'việc quá hạn là gì',
    'việc nào bị trễ',
    'quá hạn có gì',
  ];
  final overdueGold = _openDatedOn((d) => d.isBefore(_now));
  for (final q in overdueQ) {
    bases.add(_Base(q, _groupOverdue, overdueGold));
  }

  const weekQ = [
    'tuần này có gì?',
    'tuần tới có việc gì',
    'tuần sau làm gì',
    'việc tuần này là gì',
    'tuần này tôi có việc nào',
  ];
  final weekGold = _openDatedOn(
    (d) =>
        !d.isBefore(_dayStart) &&
        d.isBefore(_dayStart.add(const Duration(days: 7))),
  );
  for (final q in weekQ) {
    bases.add(_Base(q, _groupWeek, weekGold));
  }

  // Câu không cần việc nào.
  const genericQ = [
    'bạn là ai?',
    'thời tiết hôm nay thế nào?',
    'kể cho tôi một câu chuyện cười',
    '1 + 1 bằng mấy',
    'hướng dẫn nấu phở',
    'cảm ơn bạn',
    'xin chào',
    'bạn giỏi quá',
    'hôm nay trời mưa không',
    'bạn làm được gì?',
    'chào buổi sáng',
  ];
  for (final q in genericQ) {
    bases.add(_Base(q, _groupGeneric, const {}));
  }

  // Hỏi về tiền: phải bật cờ tài chính.
  const financeQ = [
    'tháng này tôi tiêu bao nhiêu?',
    'còn bao nhiêu ngân sách',
    'chi tiêu hôm nay của tôi',
    'thu nhập tháng này',
    'tôi còn lại bao nhiêu tiền',
  ];
  for (final q in financeQ) {
    bases.add(_Base(q, _groupFinance, const {}));
  }

  // Hỏi về sức khỏe: phải bật cờ sức khỏe.
  const healthQ = [
    'bmi của tôi là bao nhiêu',
    'chỉ số sức khỏe của tôi',
    'cân nặng hiện tại của tôi',
    'chiều cao của tôi bao nhiêu',
    'tôi đã đốt bao nhiêu calo',
  ];
  for (final q in healthQ) {
    bases.add(_Base(q, _groupHealth, const {}));
  }

  return bases;
}

/// Tạo kiểu viết [kind] của câu [q].
String _variant(String q, int kind) {
  switch (kind) {
    case 0:
      return q;
    case 1:
      return foldVietnamese(q);
    case 4:
      return q.toUpperCase();
  }
  final words = q.split(' ');
  var idx = 0;
  for (var i = 1; i < words.length; i++) {
    if (words[i].length > words[idx].length) {
      idx = i;
    }
  }
  final w = words[idx];
  if (w.length < 4) {
    return q;
  }
  if (kind == 2) {
    final mid = w.length ~/ 2;
    words[idx] = w.substring(0, mid) + w.substring(mid + 1);
  } else {
    final chars = w.split('');
    final tmp = chars[1];
    chars[1] = chars[2];
    chars[2] = tmp;
    words[idx] = chars.join();
  }
  return words.join(' ');
}

const _variantNames = [
  'gốc có dấu',
  'bỏ dấu',
  'xóa một chữ',
  'đảo hai chữ',
  'viết hoa',
];

class _Stat {
  int questions = 0;
  int goldTotal = 0;
  int goldFound = 0;
  int fullyCovered = 0;
  int withGold = 0;
  int picksOnGold = 0;
  int withoutGold = 0;
  int fallbackOnNoGold = 0;
  int flagChecks = 0;
  int flagCorrect = 0;

  String line(String name) {
    String pct(num a, num b) =>
        b == 0 ? '-' : '${(a / b * 100).toStringAsFixed(1)}%';
    return '${name.padRight(18)} câu ${questions.toString().padLeft(3)}  '
        'nhớ đủ việc ${pct(goldFound, goldTotal).padLeft(6)}  '
        'câu đủ hết ${pct(fullyCovered, withGold).padLeft(6)}  '
        'câu không cần việc vẫn có việc ${pct(fallbackOnNoGold, withoutGold).padLeft(6)}  '
        'cờ tài chính/sức khỏe đúng ${pct(flagCorrect, flagChecks).padLeft(6)}';
  }
}

void main() {
  test('đo độ liên quan ngữ cảnh trên 500 câu', () {
    final bases = _buildBases();
    expect(bases.length * _variantNames.length, 500);

    final byVariant = [for (var i = 0; i < 5; i++) _Stat()];
    final byGroup = <String, _Stat>{};
    final wrongRecall = <String>[];

    for (final base in bases) {
      for (var kind = 0; kind < 5; kind++) {
        final q = _variant(base.question, kind);
        final picked = ContextSelector.relevantTasks(q, _tasks, now: _now)
            .map((t) => t.title)
            .toSet();

        for (final stat in [byVariant[kind], byGroup.putIfAbsent(base.group, () => _Stat())]) {
          stat.questions++;
          if (base.gold.isNotEmpty) {
            stat.withGold++;
            stat.goldTotal += base.gold.length;
            final found = base.gold.intersection(picked);
            stat.goldFound += found.length;
            stat.picksOnGold += found.length;
            if (found.length == base.gold.length) {
              stat.fullyCovered++;
            } else if (kind == 0) {
              wrongRecall.add('${base.group}: "${base.question}" thiếu ${base.gold.difference(picked)}');
            }
          } else {
            stat.withoutGold++;
            if (picked.isNotEmpty) {
              stat.fallbackOnNoGold++;
            }
          }

          final expectFinance = base.group == _groupFinance;
          final expectHealth = base.group == _groupHealth;
          stat.flagChecks += 2;
          if (ContextSelector.wantsFinance(q) == expectFinance) {
            stat.flagCorrect++;
          }
          if (ContextSelector.wantsHealth(q) == expectHealth) {
            stat.flagCorrect++;
          }
        }
      }
    }

    // ignore: avoid_print
    print('KẾT QUẢ ĐỘ LIÊN QUAN NGỮ CẢNH (100 câu gốc × 5 kiểu viết):');
    // ignore: avoid_print
    print('-- Theo kiểu viết --');
    for (var i = 0; i < 5; i++) {
      // ignore: avoid_print
      print(byVariant[i].line(_variantNames[i]));
    }
    // ignore: avoid_print
    print('-- Theo nhóm câu hỏi --');
    for (final entry in byGroup.entries) {
      // ignore: avoid_print
      print(entry.value.line(entry.key));
    }
    // ignore: avoid_print
    print('-- Câu gốc có dấu bị thiếu việc cần thiết --');
    for (final line in wrongRecall) {
      // ignore: avoid_print
      print(line);
    }
  });
}
