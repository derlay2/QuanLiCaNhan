// Đo dự đoán trễ hạn và dự báo chi tiêu trên NGƯỜI DÙNG GIẢ LẬP.
// Chạy: flutter test benchmark/prediction_benchmark_test.dart -r expanded
//
// Vì quy luật do bộ sinh đặt ra, số liệu chỉ cho biết thuật toán có tìm lại được
// quy luật hay không, và có biết im lặng khi không có quy luật. Nó KHÔNG phải độ
// chính xác với người dùng thật.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/late_risk.dart';
import 'package:quan_ly_ca_nhan/ai/spending_forecast.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

const _users = 100;
const _categories = ['work', 'study', 'health', 'personal'];

/// 120 việc đã xong rồi 60 việc sau đó để kiểm tra.
List<TaskModel> _tasks(Random r, double Function(TaskModel) lateChance) {
  final start = DateTime(2026, 6);
  return [
    for (var i = 0; i < 180; i++)
      () {
        final due = start.add(Duration(hours: i * 20 + r.nextInt(12)));
        final task = TaskModel(
          id: '$i',
          title: 'v$i',
          createdAt: due.subtract(Duration(hours: 2 + r.nextInt(300))),
          dueDate: due,
          categoryId: _categories[r.nextInt(4)],
          priorityLevel: r.nextInt(3),
          isCompleted: true,
        );
        final late = r.nextDouble() < lateChance(task);
        return task..completedAt = due.add(Duration(hours: late ? 4 : -4));
      }(),
  ];
}

void main() {
  test('thời gian học với 400 việc', () {
    final all = [
      for (var u = 0; u < 3; u++)
        ..._tasks(Random(u), (t) => t.categoryId == 'study' ? 0.8 : 0.15),
    ];
    LateRiskModel.train(all, all.last.dueDate!);
    final watch = Stopwatch()..start();
    for (var i = 0; i < 5; i++) {
      LateRiskModel.train(all, all.last.dueDate!);
    }
    // ignore: avoid_print
    print('Thời gian học: ${watch.elapsedMilliseconds ~/ 5} ms mỗi lần');
  });

  test('dự đoán trễ hạn', () {
    final kinds = <String, double Function(TaskModel)>{
      'Hay trễ việc học': (t) => t.categoryId == 'study' ? 0.8 : 0.15,
      'Hay trễ cuối tuần và buổi tối': (t) =>
          t.dueDate!.weekday >= 6 || t.dueDate!.hour >= 18 ? 0.7 : 0.1,
      'Trễ ngẫu nhiên 30%': (_) => 0.3,
    };
    for (final kind in kinds.entries) {
      var shown = 0, hits = 0, flagged = 0, base = 0, total = 0;
      for (var u = 0; u < _users; u++) {
        final all = _tasks(Random(u), kind.value);
        final past = all.sublist(0, 120);
        final model = LateRiskModel.train(past, past.last.dueDate!);
        if (model == null) {
          continue;
        }
        shown++;
        for (final task in all.sublist(120)) {
          final open = task.copy()..isCompleted = false;
          final late = task.completedAt!.isAfter(task.dueDate!);
          total++;
          base += late ? 1 : 0;
          if (model.riskOf(open)!.probability >= 0.6) {
            flagged++;
            hits += late ? 1 : 0;
          }
        }
      }
      String percent(int a, int b) =>
          b == 0 ? '-' : '${(100 * a / b).toStringAsFixed(1)}%';
      // ignore: avoid_print
      print(
        '${kind.key.padRight(32)} bật dự đoán $shown/$_users người | '
        'tỉ lệ trễ chung ${percent(base, total)} | '
        'cảnh báo đúng ${percent(hits, flagged)} ($flagged cảnh báo) | '
        'bắt được ${percent(hits, base)} việc trễ',
      );
    }
  });

  // Nhóm thứ hai có thêm một khoản lớn (học phí, laptop) ngay trong tháng đang đo.
  for (final hasOneOff in [false, true]) {
    test('dự báo chi tiêu cuối tháng, khoản lớn một lần: $hasOneOff', () {
      for (final day in [5, 10, 15, 20]) {
        var linear = 0.0, learned = 0.0;
        for (var u = 0; u < _users; u++) {
          final r = Random(u);
          final rent = 1500000 + r.nextInt(30) * 100000;
          final rentDay = 1 + r.nextInt(12);
          final daily = 60000 + r.nextInt(150000);
          final all = <ExpenseModel>[];
          void add(DateTime d, int amount, String category, String note) =>
              all.add(
                ExpenseModel(
                  id: '${all.length}',
                  amount: amount,
                  categoryId: category,
                  date: d,
                  createdAt: d,
                  note: note,
                ),
              );
          for (var m = 8; m <= 11; m++) {
            final drift = 0.8 + r.nextDouble() * 0.4;
            add(DateTime(2026, m, rentDay), rent, 'bills', 'Tiền trọ');
            add(DateTime(2026, m, 15), 200000, 'bills', 'Wifi');
            for (var d = 1; d <= DateTime(2026, m + 1, 0).day; d++) {
              final weekend = DateTime(2026, m, d).weekday >= 6 ? 1.6 : 1.0;
              add(
                DateTime(2026, m, d),
                (daily * drift * weekend * (0.4 + r.nextDouble() * 1.2))
                    .round(),
                'food',
                'Ăn uống',
              );
            }
            if (r.nextDouble() < 0.5) {
              add(
                DateTime(2026, m, 1 + r.nextInt(28)),
                300000 + r.nextInt(900000),
                'shopping',
                'Mua sắm ${r.nextInt(99)}',
              );
            }
          }
          if (hasOneOff) {
            add(
              DateTime(2026, 11, 1 + r.nextInt(5)),
              5000000 + r.nextInt(100) * 100000,
              'education',
              'Học phí',
            );
          }
          final now = DateTime(2026, 11, day);
          int sum(Iterable<ExpenseModel> e) =>
              e.fold(0, (s, x) => s + x.amount);
          final month = all.where((e) => e.date.month == 11);
          final actual = sum(month);
          final known = all.where((e) => !e.date.isAfter(now)).toList();
          final spent = sum(month.where((e) => !e.date.isAfter(now)));
          linear += (spent / day * 30 - actual).abs() / actual;
          learned +=
              (SpendingForecast.of(known, now).total - actual).abs() / actual;
        }
        // ignore: avoid_print
        print(
          '${hasOneOff ? 'Có khoản lớn, ngày' : 'Ngày'} $day: sai số nhân đều theo ngày '
          '${(linear * 100 / _users).toStringAsFixed(1)}% | '
          'dự báo mới ${(learned * 100 / _users).toStringAsFixed(1)}%',
        );
        expect(learned, lessThan(linear));
      }
    });
  }
}
