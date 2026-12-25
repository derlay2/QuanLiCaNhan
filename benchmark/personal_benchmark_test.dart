// Đo việc học theo từng người, trên NGƯỜI DÙNG GIẢ LẬP.
// Chạy: flutter test benchmark/personal_benchmark_test.dart -r expanded
//
// Tên quán và cách nói riêng do người phát triển đặt ra, nên số liệu chỉ cho biết
// cơ chế học có chạy đúng không. Nó KHÔNG phải độ chính xác với người dùng thật.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/ai/personal_head.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';
import 'package:quan_ly_ca_nhan/utils/vietnamese_text.dart';

const _users = 40;

// --- Danh mục chi -----------------------------------------------------------

/// Tên riêng: chỉ người dùng mới biết thuộc nhóm nào.
const _places = [
  'Cô Ba', 'Tám Béo', 'chú Sáu', 'Mây Tre', 'Hoàng Yến', 'Út Lan', //
  'Phố Cũ', 'Sao Đêm', 'Bảy Hiền', 'Lá Xanh', 'Ông Tư', 'Gió Biển',
  'Minh Châu', 'Đồng Quê', 'Mộc', 'Thiên Kim', 'dì Năm', 'Bến Đò',
  'Sơn Ca', 'Hạnh Phúc', 'An Nhiên', 'Hải Âu', 'Ba Miền', 'Chợ Gạo',
];

const _common = {
  'phở bò': 'food',
  'cơm trưa': 'food',
  'đổ xăng': 'transport',
  'gửi xe': 'transport',
  'tiền điện': 'bills',
  'xem phim': 'entertainment',
  'mua thuốc': 'health',
  'học phí': 'education',
  'mua áo': 'shopping',
};

/// Cách học trước đây: giữ nguyên dấu, mọi khoản nặng như nhau.
String? _oldGuess(String note, List<ExpenseModel> history) {
  final pattern = RegExp(r'[\p{L}]{2,}', unicode: true);
  List<String> words(String text) => [
    for (final m in pattern.allMatches(text.toLowerCase())) m.group(0)!,
  ];
  final docs = <String, int>{};
  final counts = <String, Map<String, int>>{};
  final vocabulary = <String>{};
  for (final e in history) {
    docs.update(e.categoryId, (v) => v + 1, ifAbsent: () => 1);
    for (final w in words(e.note)) {
      vocabulary.add(w);
      (counts[e.categoryId] ??= {}).update(w, (v) => v + 1, ifAbsent: () => 1);
    }
  }
  final tokens = words(note);
  if (history.length >= 3 &&
      docs.length >= 2 &&
      tokens.any(vocabulary.contains)) {
    final ids = docs.keys.toList();
    final p = SentenceModel.softmax([
      for (final id in ids)
        log((docs[id]! + 1) / (history.length + ids.length)) +
            tokens
                .map(
                  (t) => log(
                    ((counts[id]![t] ?? 0) + 1) /
                        (counts[id]!.values.reduce((a, b) => a + b) +
                            vocabulary.length),
                  ),
                )
                .reduce((a, b) => a + b),
    ]);
    final best = p.indexOf(p.reduce(max));
    if (p[best] >= 0.6) {
      return ids[best];
    }
  }
  return SentenceModel.expenseCategory(note) ??
      ExpenseTextParser.parse(note).categoryId;
}

// --- Ý định -----------------------------------------------------------------

const _slang = {
  'add_task': ['chốt kèo {v} {t}', 'lên sóng {v} {t}', 'ghim {v} {t}'],
  'move_task': ['lùi kèo {v} qua {t}', 'đẩy {v} xuống {t}', 'delay {v} {t}'],
  'cancel_task': ['bể kèo {v}', 'cho {v} bay màu', 'dẹp {v} luôn'],
  'expense': ['bay {m} {b}', 'cháy túi {m} {b}', 'thủng ví {m} vì {b}'],
  'income': ['lúa về {m}', 'hốt được {m}', 'có lộc {m}'],
};
const _slots = {
  '{v}': [
    'đá banh', 'họp lớp', 'nộp bài', 'khám răng', 'đón em', 'tập gym', //
    'gặp khách', 'học nhóm', 'sửa xe', 'ăn cưới', 'dọn nhà',
  ],
  '{t}': ['thứ 6', 'mai', 'tối nay', 'chủ nhật', '7h tối', 'tuần sau'],
  '{m}': ['50k', '120k', '1tr', '35k', '2 triệu', '15k'],
  '{b}': ['trà sữa', 'cô Ba', 'đôi giày', 'tiệm net', 'xăng', 'sách'],
};

String _fill(String pattern, Random r) {
  var text = pattern;
  _slots.forEach((slot, values) {
    text = text.replaceAll(slot, values[r.nextInt(values.length)]);
  });
  return text;
}

String _percent(int part, int all) =>
    '${(part * 100 / all).toStringAsFixed(1)}%';

void main() {
  setUpAll(() {
    SentenceModel.instance = SentenceModel.fromBytes(
      ByteData.sublistView(File(SentenceModel.asset).readAsBytesSync()),
    );
  });

  test('danh mục chi: trước và sau khi nâng cấp', () {
    const phases = ['khoản 1-20', 'khoản 21-100', 'khoản 101-200'];
    final tested = List.filled(3, 0);
    final before = List.filled(3, 0);
    final after = List.filled(3, 0);
    final random = Random(1);
    final changed = [0, 0, 0];
    for (var u = 0; u < _users; u++) {
      final places = ([..._places]..shuffle(random)).take(12).toList();
      final ids = categoriesFor(isIncome: false).map((c) => c.id).toList();
      final truth = {for (final p in places) p: ids[random.nextInt(8)]};
      final history = <ExpenseModel>[];
      for (var i = 0; i < 200; i++) {
        // Giữa chừng, hai quán quen đổi nhóm.
        if (i == 100) {
          for (final p in places.take(2)) {
            truth[p] = ids[(ids.indexOf(truth[p]!) + 3) % 8];
          }
        }
        // Quán đứng trước được ghé nhiều hơn.
        final place = places[min(random.nextInt(12), random.nextInt(12))];
        final isPlace = random.nextDouble() < 0.6;
        final note = isPlace
            ? place
            : _common.keys.elementAt(random.nextInt(_common.length));
        final gold = isPlace ? truth[place]! : _common[note]!;
        final typed = random.nextDouble() < 0.4 ? foldVietnamese(note) : note;
        final phase = i < 20
            ? 0
            : i < 100
            ? 1
            : 2;
        final old = _oldGuess(typed, history) == gold;
        final now =
            CategoryLearner.guess(typed, isIncome: false, history: history) ==
            gold;
        tested[phase]++;
        if (old) before[phase]++;
        if (now) after[phase]++;
        if (i >= 100 && isPlace && places.indexOf(place) < 2) {
          changed[0]++;
          if (old) changed[1]++;
          if (now) changed[2]++;
        }
        final date = DateTime(2026, 6).add(Duration(days: i));
        history.add(
          ExpenseModel(
            id: '$i',
            amount: 1,
            categoryId: gold,
            date: date,
            createdAt: date,
            note: typed,
          ),
        );
      }
    }
    for (var i = 0; i < 3; i++) {
      // ignore: avoid_print
      print(
        '${phases[i].padRight(14)} trước ${_percent(before[i], tested[i])}  '
        'sau ${_percent(after[i], tested[i])}',
      );
    }
    // ignore: avoid_print
    print(
      'Riêng quán đã đổi nhóm: trước ${_percent(changed[1], changed[0])}  '
      'sau ${_percent(changed[2], changed[0])}',
    );
    expect(after[2], greaterThan(before[2]));
  });

  test('ý định: lớp học riêng', () {
    final model = SentenceModel.instance!;
    final common = [
      for (final item
          in (jsonDecode(File('test/fixtures/hieu_cau.json').readAsStringSync())
                  as List)
              .cast<Map<String, dynamic>>())
        if ((item['cau'] as String).trim().isNotEmpty) item['cau'] as String,
    ];
    String before(String text) => model.intent(text).label;

    for (final consistent in [true, false]) {
      for (final count in [12, 20, 40, 100]) {
        final watch = Stopwatch();
        var used = 0;
        var base = 0;
        var mine = 0;
        var total = 0;
        var kept = 0;
        for (var u = 0; u < _users; u++) {
          final r = Random(u);
          final own = {
            for (final e in _slang.entries)
              e.key: ([...e.value]..shuffle(r)).take(2).toList(),
          };
          Sample make() {
            if (r.nextDouble() < 0.4) {
              final text = common[r.nextInt(common.length)];
              return (text: text, label: before(text));
            }
            final intent = _slang.keys.elementAt(r.nextInt(_slang.length));
            return (
              text: _fill(own[intent]![r.nextInt(2)], r),
              label: consistent
                  ? intent
                  : model.labels['intent']![r.nextInt(7)],
            );
          }

          final samples = [for (var i = 0; i < count; i++) make()];
          final later = [for (var i = 0; i < 50; i++) make()];
          watch.start();
          final head = PersonalHead.train(
            model,
            'intent',
            samples,
            before: before,
          ).head;
          watch.stop();
          if (head != null) used++;
          String guess(String text) =>
              head?.predict(text).label ?? before(text);
          for (final s in later) {
            total++;
            if (before(s.text) == s.label) base++;
            if (guess(s.text) == s.label) mine++;
          }
          kept += common.where((c) => guess(c) == before(c)).length;
        }
        // ignore: avoid_print
        print(
          '${consistent ? 'Có cách nói riêng' : 'Bấm lung tung    '} '
          '${'$count'.padLeft(3)} câu: có sẵn ${_percent(base, total)}  '
          'sau khi học ${_percent(mine, total)}  '
          'bật lớp riêng $used/$_users  '
          'câu thông thường giữ nguyên '
          '${_percent(kept, common.length * _users)}  '
          '${watch.elapsedMilliseconds ~/ _users} ms',
        );
      }
    }
  });
}
