import 'dart:math' as math;

import '../models/expense_model.dart';
import '../utils/expense_options.dart';
import '../utils/vietnamese_text.dart';
import 'personal_memory.dart';
import 'sentence_model.dart';

class CategoryPrediction {
  const CategoryPrediction(this.categoryId, this.confidence);

  final String categoryId;
  final double confidence;
}

/// Một từ, hoặc vài từ luôn đi cùng nhau, app đã học từ ghi chú của người dùng.
class LearnedWord {
  const LearnedWord({
    required this.words,
    required this.display,
    required this.categoryId,
    required this.count,
    required this.total,
  });

  /// Các từ đã bỏ dấu.
  final List<String> words;
  final String display;
  final String categoryId;

  /// [count] trong [total] khoản có từ này thuộc [categoryId].
  final int count;
  final int total;
}

/// Học danh mục chi tiêu từ chính các khoản người dùng đã ghi (kể cả những
/// lần tự sửa danh mục), bằng Naive Bayes trên các từ trong ghi chú.
///
/// Ví dụ ghi "Highland 45k" vài lần vào Ăn uống thì lần sau app tự đoán đúng,
/// dù "highland" không có trong danh sách từ khóa cố định. Từ được bỏ dấu, nên
/// học "cà phê" thì nhận ra cả "ca phe". Khoản càng cũ càng nhẹ, để app theo
/// kịp khi thói quen thay đổi.
class CategoryLearner {
  CategoryLearner._();

  static const minSamples = 3;
  static const minConfidence = 0.6;

  /// Sau từng này ngày thì một khoản chỉ còn nặng bằng nửa khoản mới nhất.
  static const halfLifeDays = 60;

  static final _tokenPattern = RegExp(r'[\p{L}]{2,}', unicode: true);

  /// Bỏ dấu khá tốn, mà mỗi lần gõ phím lại đọc cả lịch sử.
  static final _cache = <String, List<String>>{};

  static List<String> _words(String text) => _tokenPattern
      .allMatches(text.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();

  static List<String> tokenize(String text) {
    if (_cache.length > 5000) {
      _cache.clear();
    }
    return _cache[text] ??= _words(text).map(foldVietnamese).toList();
  }

  /// Các từ của một khoản cũ, trừ những từ người dùng đã bảo quên.
  static List<String> _remembered(
    ExpenseModel expense,
    Map<String, DateTime?> forgotten,
  ) {
    final written = expense.updatedAt ?? expense.createdAt;
    return [
      for (final word in tokenize(expense.note))
        if (forgotten.putIfAbsent(
              word,
              () => PersonalMemory.forgottenAt(PersonalMemory.wordTopic(word)),
            )
            case final at when at == null || written.isAfter(at))
          word,
    ];
  }

  /// Đúng ghi chú này đã từng ghi: theo số đông của ba lần gần nhất.
  static String? _sameNote(
    List<String> tokens,
    List<(ExpenseModel, List<String>)> history,
  ) {
    final note = tokens.join(' ');
    final same = [
      for (final (expense, words) in history)
        if (words.join(' ') == note) expense,
    ]..sort((a, b) => b.date.compareTo(a.date));
    if (same.isEmpty) {
      return null;
    }
    final votes = <String, int>{};
    for (final expense in same.take(3)) {
      votes.update(expense.categoryId, (v) => v + 1, ifAbsent: () => 1);
    }
    // Bằng phiếu thì lần gần nhất thắng, vì nó được đếm trước.
    return votes.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  static CategoryPrediction? predict(
    String note, {
    required bool isIncome,
    required Iterable<ExpenseModel> history,
  }) {
    final tokens = tokenize(note);
    if (tokens.isEmpty) {
      return null;
    }
    final forgotten = <String, DateTime?>{};
    final samples = <(ExpenseModel, List<String>)>[
      for (final expense in history)
        if (expense.isIncome == isIncome)
          if (_remembered(expense, forgotten) case final words
              when words.isNotEmpty)
            (expense, words),
    ];
    final same = _sameNote(tokens, samples);
    if (same != null) {
      return CategoryPrediction(same, 1);
    }
    if (samples.length < minSamples) {
      return null;
    }

    final newest = samples
        .map((s) => s.$1.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final docCount = <String, double>{};
    final tokenCount = <String, Map<String, double>>{};
    final totalTokens = <String, double>{};
    final vocabulary = <String>{};
    for (final (expense, words) in samples) {
      final weight = math
          .pow(0.5, newest.difference(expense.date).inDays / halfLifeDays)
          .toDouble();
      final category = expense.categoryId;
      docCount.update(category, (v) => v + weight, ifAbsent: () => weight);
      final counts = tokenCount.putIfAbsent(category, () => {});
      for (final word in words) {
        counts.update(word, (v) => v + weight, ifAbsent: () => weight);
        vocabulary.add(word);
      }
      totalTokens.update(
        category,
        (v) => v + weight * words.length,
        ifAbsent: () => weight * words.length,
      );
    }

    // Cần ít nhất một từ đã từng gặp, nếu không thì để bộ từ khóa cố định đoán.
    if (!tokens.any(vocabulary.contains)) {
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
    final all = docCount.values.reduce((a, b) => a + b);
    final scores = [
      for (final category in categories)
        () {
          final counts = tokenCount[category]!;
          final total = totalTokens[category]!;
          var score = math.log(
            (docCount[category]! + 1) / (all + categories.length),
          );
          for (final token in tokens) {
            score += math.log(
              ((counts[token] ?? 0) + 1) / (total + vocabulary.length),
            );
          }
          return score;
        }(),
    ];
    final p = SentenceModel.softmax(scores);
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[best]) {
        best = i;
      }
    }
    return p[best] < minConfidence
        ? null
        : CategoryPrediction(categories[best], p[best]);
  }

  /// Các từ gắn chắc với một danh mục: gặp từ 2 lần, và từ 70% số lần thuộc
  /// cùng danh mục. Từ gặp nhiều nhất đứng trước.
  static List<LearnedWord> learnedWords(Iterable<ExpenseModel> history) {
    final forgotten = <String, DateTime?>{};
    final seenIn = <String, List<ExpenseModel>>{};
    final spelling = <String, String>{};
    for (final expense in history) {
      for (final word in _words(expense.note)) {
        final folded = foldVietnamese(word);
        if (word != folded || !spelling.containsKey(folded)) {
          spelling[folded] = word;
        }
      }
      for (final word in _remembered(expense, forgotten).toSet()) {
        (seenIn[word] ??= []).add(expense);
      }
    }
    // "Cô" và "Ba" luôn ở cùng những khoản đó thì hiện thành "cô ba".
    final groups = <String, List<String>>{};
    seenIn.forEach((word, expenses) {
      (groups[expenses.map((e) => e.id).join('|')] ??= []).add(word);
    });
    final result = <LearnedWord>[];
    for (final words in groups.values) {
      final expenses = seenIn[words.first]!;
      final counts = <String, int>{};
      for (final expense in expenses) {
        counts.update(expense.categoryId, (v) => v + 1, ifAbsent: () => 1);
      }
      final top = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
      if (expenses.length >= 2 && top.value >= expenses.length * 0.7) {
        result.add(
          LearnedWord(
            words: words,
            display: words.map((w) => spelling[w] ?? w).join(' '),
            categoryId: top.key,
            count: top.value,
            total: expenses.length,
          ),
        );
      }
    }
    return result..sort((a, b) => b.count.compareTo(a.count));
  }

  /// Đoán lại [recent] khoản chi gần nhất, mỗi khoản chỉ dùng những khoản ghi
  /// trước nó, rồi so với nhóm đã lưu.
  static ({int correct, int tested}) accuracy(
    Iterable<ExpenseModel> history, {
    int recent = 20,
  }) {
    final items = [
      for (final e in history)
        if (!e.isIncome && tokenize(e.note).isNotEmpty) e,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final from = math.max(0, items.length - recent);
    var correct = 0;
    for (var i = from; i < items.length; i++) {
      final guess = CategoryLearner.guess(
        items[i].note,
        isIncome: false,
        history: items.take(i),
      );
      if (guess == items[i].categoryId) {
        correct++;
      }
    }
    return (correct: correct, tested: items.length - from);
  }

  /// Cụm từ mà từ đầu có nghĩa khác hẳn khi đứng riêng: "thuốc lá" không phải
  /// thuốc, "cà vạt" không phải cà. Cụm dài hơn được xét trước.
  static const _compounds = {
    'other_expense': ['thuốc lá', 'thuốc lào'],
    'shopping': [
      'thuốc trừ sâu',
      'thuốc diệt',
      'thuốc nhuộm',
      'cà vạt',
      'bàn ăn',
      'bàn là',
      'nồi cơm',
      'nước lau',
      'nước rửa',
      'nước giặt',
      'nước xả',
      'nước tẩy',
      'nước hoa',
      'kem đánh răng',
      'kem chống nắng',
      'kem dưỡng',
      'kem nền',
    ],
    'food': [
      'đặt bàn ăn',
      'nước hoa quả',
      'kem dâu',
      'kem que',
      'kem ly',
      'kem ốc quế',
      'kem dừa',
      'kem sữa',
      'kem vani',
    ],
    'health': ['phim chụp', 'chụp phim', 'chụp x quang', 'chụp răng'],
  };

  static String? _compoundCategory(String note) {
    final words = VietnameseWords(note);
    String? best;
    var length = 0;
    for (final MapEntry(key: category, value: phrases) in _compounds.entries) {
      for (final phrase in phrases) {
        if (phrase.length > length && words.contains(phrase)) {
          best = category;
          length = phrase.length;
        }
      }
    }
    return best;
  }

  /// Đoán danh mục: ưu tiên điều đã học từ người dùng, rồi tới cụm từ dễ nhầm,
  /// mạng nơ-ron, cuối cùng là từ khóa. Thứ tự này chọn theo số đo ở `docs/BENCHMARK.md`.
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
    final predicted = isIncome
        ? null
        : _compoundCategory(note) ?? SentenceModel.expenseCategory(note);
    if (predicted != null) {
      return predicted;
    }
    final parsed = ExpenseTextParser.parse(note);
    return parsed.isIncome == isIncome ? parsed.categoryId : null;
  }
}
