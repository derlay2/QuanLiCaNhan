// Đo độ chính xác đoán danh mục chi tiêu và độ trễ phân tích câu nhập nhanh.
//
// Ba cách đoán được so sánh trên cùng một bộ câu có nhãn viết tay:
//   1. Từ khóa cố định (ExpenseTextParser)
//   2. Naive Bayes học từ lịch sử (CategoryLearner.predict)
//   3. Kết hợp như app dùng (CategoryLearner.guess: học trước, từ khóa sau)
//
// Bộ câu này nhỏ (xem số lượng khi chạy) và do người viết soạn, nên kết quả
// chỉ mang tính tham khảo, không phải đánh giá trên dữ liệu người dùng thật.
//
// Chạy: flutter test benchmark/nlp_accuracy_test.dart -r expanded

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';

typedef _Case = ({String text, String label});

// Lịch sử học của Naive Bayes: ghi chú không dấu lẫn có dấu, tên quán và
// dịch vụ mà từ khóa cố định không có.
final List<_Case> _train = [
  (text: 'Highland sáng', label: 'food'),
  (text: 'highland 45k', label: 'food'),
  (text: 'Phúc Long trưa', label: 'food'),
  (text: 'Shopee áo thun', label: 'shopping'),
  (text: 'shopee giày', label: 'shopping'),
  (text: 'Uniqlo quần', label: 'shopping'),
  (text: 'Grab đi làm', label: 'transport'),
  (text: 'grab về nhà', label: 'transport'),
  (text: 'Netflix tháng', label: 'entertainment'),
  (text: 'netflix gói', label: 'entertainment'),
  (text: 'Tiền điện tháng', label: 'bills'),
  (text: 'tien dien nha', label: 'bills'),
  (text: 'Gym tháng', label: 'health'),
  (text: 'gym phòng tập', label: 'health'),
];

// Bộ kiểm tra: một nửa có từ khóa cố định, một nửa không.
final List<_Case> _test = [
  (text: 'Cà phê sáng 35k', label: 'food'),
  (text: 'cafe 40k', label: 'food'),
  (text: 'Cơm trưa 45k', label: 'food'),
  (text: 'Highland 50k', label: 'food'),
  (text: 'Trà sữa 30k', label: 'food'),
  (text: 'Phở bò 60k', label: 'food'),
  (text: 'Đổ xăng 100k', label: 'transport'),
  (text: 'Grab về nhà 42k', label: 'transport'),
  (text: 'Vé xe buýt 7k', label: 'transport'),
  (text: 'Mua áo 300k', label: 'shopping'),
  (text: 'Shopee tai nghe 250k', label: 'shopping'),
  (text: 'Uniqlo áo khoác 500k', label: 'shopping'),
  (text: 'Tiền điện 350k', label: 'bills'),
  (text: 'Tiền nước tháng này 120k', label: 'bills'),
  (text: 'Netflix 260k', label: 'entertainment'),
  (text: 'Xem phim 120k', label: 'entertainment'),
  (text: 'Gym 500k', label: 'health'),
  (text: 'Khám răng 800k', label: 'health'),
  (text: 'Mua sách học tiếng Anh 150k', label: 'education'),
  (text: 'Học phí khóa Python 1tr', label: 'education'),
];

ExpenseModel _expense(int i, _Case c) => ExpenseModel(
  id: 'train-$i',
  amount: 10000,
  categoryId: c.label,
  date: DateTime(2026, 12, 1),
  createdAt: DateTime(2026, 12, 1),
  note: c.text,
);

void main() {
  test('do do chinh xac doan danh muc va do tre', () {
    final history = [
      for (var i = 0; i < _train.length; i++) _expense(i, _train[i]),
    ];

    var keywordHit = 0;
    var learnerAnswered = 0;
    var learnerHit = 0;
    var combinedHit = 0;
    final keywordWrong = <String>[];

    for (final c in _test) {
      final keyword = ExpenseTextParser.parse(c.text).categoryId;
      if (keyword == c.label) {
        keywordHit++;
      } else {
        keywordWrong.add(
          '${c.text} -> ${keyword ?? "null"} (đúng: ${c.label})',
        );
      }

      final learned = CategoryLearner.predict(
        c.text,
        isIncome: false,
        history: history,
      );
      if (learned != null) {
        learnerAnswered++;
        if (learned.categoryId == c.label) {
          learnerHit++;
        }
      }

      final combined = CategoryLearner.guess(
        c.text,
        isIncome: false,
        history: history,
      );
      if (combined == c.label) {
        combinedHit++;
      }
    }

    final n = _test.length;
    String pct(int a, int b) =>
        b == 0 ? '—' : '${(100 * a / b).toStringAsFixed(1)}%';

    // ignore: avoid_print
    print('--- Bộ kiểm tra: $n câu, lịch sử học: ${_train.length} câu ---');
    // ignore: avoid_print
    print('Từ khóa cố định:      đúng $keywordHit/$n (${pct(keywordHit, n)})');
    // ignore: avoid_print
    print(
      'Naive Bayes (riêng):  trả lời $learnerAnswered/$n, '
      'đúng $learnerHit/$learnerAnswered (${pct(learnerHit, learnerAnswered)})',
    );
    // ignore: avoid_print
    print(
      'Kết hợp (app dùng):   đúng $combinedHit/$n (${pct(combinedHit, n)})',
    );
    // ignore: avoid_print
    print('Từ khóa sai:');
    for (final line in keywordWrong) {
      // ignore: avoid_print
      print('  $line');
    }

    // Độ trễ: phân tích một câu nhập nhanh, lặp nhiều lần.
    const iterations = 2000;
    final sw = Stopwatch()..start();
    for (var i = 0; i < iterations; i++) {
      ExpenseTextParser.parse(_test[i % _test.length].text);
    }
    sw.stop();
    final perCallUs = sw.elapsedMicroseconds / iterations;
    // ignore: avoid_print
    print(
      'Độ trễ ExpenseTextParser.parse: '
      '${perCallUs.toStringAsFixed(1)} µs/câu ($iterations lần)',
    );

    final swLearn = Stopwatch()..start();
    for (var i = 0; i < iterations; i++) {
      CategoryLearner.predict(
        _test[i % _test.length].text,
        isIncome: false,
        history: history,
      );
    }
    swLearn.stop();
    // ignore: avoid_print
    print(
      'Độ trễ CategoryLearner.predict (${history.length} lịch sử): '
      '${(swLearn.elapsedMicroseconds / iterations).toStringAsFixed(1)} µs/câu',
    );

    // Benchmark: chỉ kiểm tra bộ đo chạy đúng số câu, số liệu đọc từ log ở trên.
    expect(n, _test.length);
  });
}
