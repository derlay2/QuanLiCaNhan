// Đo độ chính xác gợi ý danh mục chi tiêu.
// Chạy: flutter test benchmark/category_benchmark_test.dart
//
// Bộ dữ liệu: 120 ghi chú chi tiêu tiếng Việt, 8 danh mục chi, 15 ghi chú mỗi danh mục.
// Đánh giá bằng 5-fold chéo: mỗi lần lấy 4 phần làm lịch sử để học, 1 phần để kiểm tra.
// So sánh 6 cách:
//   1. Đoán theo đa số (danh mục xuất hiện nhiều nhất trong lịch sử).
//   2. Từ khóa cố định (ExpenseTextParser).
//   3. Naive Bayes đã học (CategoryLearner.predict), chỉ tính khi có đủ dữ liệu.
//   4. Mạng nơ-ron (SentenceModel), không học thêm từ 120 ghi chú này.
//   5. Từ khóa trước, không có thì mạng nơ-ron.
//   6. Đường thực tế của app (CategoryLearner.guess).
// Từ vựng huấn luyện trùng y nguyên một phần ghi chú, nên có thêm bảng chỉ tính
// các ghi chú KHÔNG trùng (đọc từ ml/tu_vung_tam.py).

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/utils/expense_options.dart';

const _labeled = <String, List<String>>{
  'food': [
    'cà phê sữa',
    'trà sữa trân châu',
    'cơm trưa văn phòng',
    'phở bò',
    'bún chả hà nội',
    'highland latte',
    'bánh mì sáng',
    'ăn lẩu với bạn',
    'mua rau củ chợ',
    'đồ ăn grab food',
    'ăn sáng',
    'pizza tối',
    'bia với bạn',
    'mua trái cây',
    'gà rán',
  ],
  'transport': [
    'đổ xăng xe máy',
    'gửi xe',
    'grab về nhà',
    'vé xe buýt',
    'taxi sân bay',
    'rửa xe',
    'phí cầu đường',
    'vé tàu',
    'be đi làm',
    'bảo dưỡng xe',
    'phí gửi ô tô',
    'xăng xe',
    'xe ôm',
    'vé máy bay',
    'thay nhớt xe',
  ],
  'shopping': [
    'mua áo thun',
    'shopee đơn hàng',
    'mua giày',
    'quần jean',
    'lazada mỹ phẩm',
    'tiki sách',
    'mua kem đánh răng',
    'mua đồ gia dụng',
    'mua son',
    'túi xách',
    'mua quà tặng',
    'đặt hàng online',
    'mua khẩu trang',
    'sắm đồ tết',
    'mua nước hoa',
  ],
  'bills': [
    'tiền điện',
    'tiền nước',
    'tiền internet wifi',
    'tiền nhà tháng 12',
    'phí chung cư',
    'cước điện thoại',
    'tiền gas',
    'phí quản lý',
    'tiền rác',
    'đóng tiền điện',
    'gia hạn gói cloud',
    'bảo hiểm xe',
    'phí ngân hàng',
    'tiền thuê phòng',
    'cước 4g',
  ],
  'entertainment': [
    'xem phim cgv',
    'netflix',
    'karaoke bạn bè',
    'vé concert',
    'spotify premium',
    'nạp thẻ game',
    'du lịch đà lạt',
    'vé bảo tàng',
    'đi bowling',
    'xem bóng đá',
    'steam mua game',
    'vé công viên nước',
    'đi chơi cuối tuần',
    'youtube premium',
    'vé xem triển lãm',
  ],
  'health': [
    'khám răng',
    'mua thuốc cảm',
    'khám bệnh tổng quát',
    'đi nha khoa',
    'vitamin c',
    'phòng gym tháng',
    'xét nghiệm máu',
    'kính cận',
    'thuốc ho',
    'bảo hiểm y tế',
    'massage thư giãn',
    'khám mắt',
    'tiêm phòng',
    'viên uống bổ sung',
    'thuốc đau đầu',
  ],
  'education': [
    'học phí tiếng anh',
    'mua sách giáo trình',
    'khóa học udemy',
    'lệ phí thi ielts',
    'học phí đại học kỳ 2',
    'đăng ký coursera',
    'văn phòng phẩm',
    'photo tài liệu',
    'lớp vẽ',
    'học phí lớp piano',
    'sách tham khảo toán',
    'thi chứng chỉ',
    'tiền in luận văn',
    'đóng học phí',
    'lớp kỹ năng mềm',
  ],
  'other_expense': [
    'cho mẹ',
    'từ thiện',
    'tiền mừng cưới',
    'biếu ông bà',
    'đóng góp lớp',
    'phạt vi phạm',
    'trả nợ bạn',
    'tiền hội',
    'quỹ lớp',
    'lì xì',
    'phí rút tiền atm',
    'sửa đồ',
    'giặt ủi',
    'mua hoa tươi',
    'tiền tip',
  ],
};

ExpenseModel _expense(String note, String categoryId, int index) =>
    ExpenseModel(
      id: 'e$index',
      amount: 50000,
      categoryId: categoryId,
      date: DateTime(2026, 12, 1),
      createdAt: DateTime(2026, 12, 1),
      note: note,
    );

class _Tally {
  int total = 0;
  int answered = 0;
  int correct = 0;

  void add({required String? predicted, required String gold}) {
    total++;
    if (predicted == null) {
      return;
    }
    answered++;
    if (predicted == gold) {
      correct++;
    }
  }

  String line(String name) {
    final coverage = total == 0 ? 0 : answered / total * 100;
    final accuracy = answered == 0 ? 0 : correct / answered * 100;
    final overall = total == 0 ? 0 : correct / total * 100;
    return '${name.padRight(34)} phủ ${coverage.toStringAsFixed(1).padLeft(5)}%  '
        'đúng khi trả lời ${accuracy.toStringAsFixed(1).padLeft(5)}%  '
        'đúng tổng thể ${overall.toStringAsFixed(1).padLeft(5)}%  '
        '($correct/$total đúng, $answered trả lời)';
  }
}

void main() {
  test('đo độ chính xác gợi ý danh mục bằng 5-fold chéo', () {
    final bytes = File(SentenceModel.asset).readAsBytesSync();
    SentenceModel.instance = SentenceModel.fromBytes(
      ByteData.sublistView(bytes),
    );
    final source = File('ml/tu_vung_tam.py').readAsStringSync();
    final trained = source
        .substring(source.indexOf('EXPENSE = {'), source.indexOf('INCOME ='))
        .split(RegExp(r'[,\n]'))
        .map((s) => s.trim())
        .toSet();

    for (final onlyNew in [false, true]) {
      final tallies = <String, _Tally>{};
      void add(String name, String? predicted, String gold) => tallies
          .putIfAbsent(name, _Tally.new)
          .add(predicted: predicted, gold: gold);

      var index = 0;
      for (var fold = 0; fold < 5; fold++) {
        // Lịch sử của fold này: tất cả ghi chú không thuộc fold.
        final history = <ExpenseModel>[];
        final testSet = <(String, String)>[];
        for (final entry in _labeled.entries) {
          for (var i = 0; i < entry.value.length; i++) {
            final note = entry.value[i];
            if (i % 5 != fold) {
              history.add(_expense(note, entry.key, index++));
            } else if (!onlyNew || !trained.contains(note)) {
              testSet.add((note, entry.key));
            }
          }
        }
        final counts = <String, int>{};
        for (final e in history) {
          counts.update(e.categoryId, (v) => v + 1, ifAbsent: () => 1);
        }
        final top = counts.entries
            .reduce((a, b) => a.value >= b.value ? a : b)
            .key;

        for (final (note, gold) in testSet) {
          final keyword = ExpenseTextParser.parse(note).categoryId;
          final model = SentenceModel.expenseCategory(note);
          add('1. Đa số', top, gold);
          add('2. Từ khóa cố định', keyword, gold);
          add(
            '3. Naive Bayes đã học',
            CategoryLearner.predict(
              note,
              isIncome: false,
              history: history,
            )?.categoryId,
            gold,
          );
          add('4. Mạng nơ-ron', model, gold);
          add('5a. Từ khóa rồi mạng nơ-ron', keyword ?? model, gold);
          add('5b. Mạng nơ-ron rồi từ khóa', model ?? keyword, gold);
          add(
            '6. Đường thực tế của app',
            CategoryLearner.guess(note, isIncome: false, history: history),
            gold,
          );
        }
      }
      // ignore: avoid_print
      print(
        '\n${onlyNew ? 'CHỈ GHI CHÚ KHÔNG TRÙNG TỪ VỰNG HUẤN LUYỆN' : 'CẢ 120 GHI CHÚ'}',
      );
      for (final entry in tallies.entries) {
        // ignore: avoid_print
        print(entry.value.line(entry.key));
      }
      expect(tallies['2. Từ khóa cố định']!.total, onlyNew ? 82 : 120);
    }
  });
}
