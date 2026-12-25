import 'dart:math' as math;

import '../models/expense_model.dart';
import '../utils/expense_options.dart';
import 'sentence_model.dart';

class CategoryPrediction {
  const CategoryPrediction(this.categoryId, this.confidence);

  final String categoryId;
  final double confidence;
}

/// Học danh mục chi tiêu từ chính các khoản người dùng đã ghi (kể cả những
/// lần tự sửa danh mục), bằng Naive Bayes trên các từ trong ghi chú.
///
/// Ví dụ ghi "Highland 45k" vài lần vào Ăn uống thì lần sau app tự đoán đúng,
/// dù "highland" không có trong danh sách từ khóa cố định.
class CategoryLearner {
  CategoryLearner._();

  static const minSamples = 3;
  static const minConfidence = 0.6;

  static final _tokenPattern = RegExp(r'[\p{L}]{2,}', unicode: true);

  static List<String> tokenize(String text) => _tokenPattern
      .allMatches(text.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();

  static CategoryPrediction? predict(
    String note, {
    required bool isIncome,
    required Iterable<ExpenseModel> history,
  }) {
    final tokens = tokenize(note);
    if (tokens.isEmpty) {
      return null;
    }

    final docCount = <String, int>{};
    final tokenCount = <String, Map<String, int>>{};
    final totalTokens = <String, int>{};
    final vocabulary = <String>{};
    var samples = 0;
    for (final expense in history) {
      if (expense.isIncome != isIncome) {
        continue;
      }
      final words = tokenize(expense.note);
      if (words.isEmpty) {
        continue;
      }
      samples++;
      final category = expense.categoryId;
      docCount.update(category, (v) => v + 1, ifAbsent: () => 1);
      final counts = tokenCount.putIfAbsent(category, () => {});
      for (final word in words) {
        counts.update(word, (v) => v + 1, ifAbsent: () => 1);
        vocabulary.add(word);
      }
      totalTokens.update(
        category,
        (v) => v + words.length,
        ifAbsent: () => words.length,
      );
    }

    // Cần đủ dữ liệu và ít nhất một từ đã từng gặp, nếu không thì để bộ từ
    // khóa cố định đoán.
    if (samples < minSamples || !tokens.any(vocabulary.contains)) {
      return null;
    }

    // Chỉ xét danh mục người dùng đã từng dùng: danh mục chưa có dữ liệu sẽ
    // được làm trơn thành xác suất cao một cách vô lý.
    final categories = categoriesFor(
      isIncome: isIncome,
    ).map((c) => c.id).where(docCount.containsKey).toList();
    if (categories.length < 2) {
      return null;
    }
    final v = vocabulary.length;
    final logScores = <String, double>{};
    for (final category in categories) {
      final docs = docCount[category] ?? 0;
      var score = math.log((docs + 1) / (samples + categories.length));
      final counts = tokenCount[category] ?? const {};
      final total = totalTokens[category] ?? 0;
      for (final token in tokens) {
        score += math.log(((counts[token] ?? 0) + 1) / (total + v));
      }
      logScores[category] = score;
    }

    // Đổi log-score sang xác suất (softmax).
    final maxScore = logScores.values.reduce(math.max);
    final exp = {
      for (final e in logScores.entries) e.key: math.exp(e.value - maxScore),
    };
    final sum = exp.values.reduce((a, b) => a + b);
    final best = exp.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final confidence = best.value / sum;
    if (confidence < minConfidence) {
      return null;
    }
    return CategoryPrediction(best.key, confidence);
  }

  /// Đoán danh mục: ưu tiên điều đã học từ người dùng, rồi tới mạng nơ-ron,
  /// cuối cùng là từ khóa. Thứ tự này chọn theo số đo ở `docs/BENCHMARK.md`.
  static String? guess(
    String note, {
    required bool isIncome,
    required Iterable<ExpenseModel> history,
  }) {
    final learned = predict(note, isIncome: isIncome, history: history);
    if (learned != null) {
      return learned.categoryId;
    }
    // Mạng nơ-ron chỉ học danh mục chi, không học danh mục thu.
    final predicted = isIncome ? null : SentenceModel.expenseCategory(note);
    if (predicted != null) {
      return predicted;
    }
    final parsed = ExpenseTextParser.parse(note);
    return parsed.isIncome == isIncome ? parsed.categoryId : null;
  }
}
