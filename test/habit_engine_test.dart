import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/category_learner.dart';
import 'package:quan_ly_ca_nhan/ai/habit_engine.dart';
import 'package:quan_ly_ca_nhan/ai/suggestion.dart';
import 'package:quan_ly_ca_nhan/models/expense_model.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

var _id = 0;

ExpenseModel _expense(
  DateTime date,
  int amount, {
  String category = 'food',
  String note = '',
  bool isIncome = false,
}) => ExpenseModel(
  id: 'e${_id++}',
  amount: amount,
  categoryId: category,
  date: date,
  createdAt: date,
  note: note,
  isIncome: isIncome,
);

TaskModel _task({
  required String title,
  required DateTime createdAt,
  DateTime? dueDate,
  DateTime? completedAt,
  String category = 'work',
  int priority = 1,
}) => TaskModel(
  id: 't${_id++}',
  title: title,
  createdAt: createdAt,
  dueDate: dueDate,
  isCompleted: completedAt != null,
  completedAt: completedAt,
  categoryId: category,
  priorityLevel: priority,
);

Suggestion? _ofType(List<Suggestion> items, SuggestionType type) =>
    items.where((s) => s.type == type).firstOrNull;

void main() {
  // Thu Hai 28/09/2026.
  final now = DateTime(2026, 9, 28, 10);

  group('chi tieu', () {
    test('du bao vuot ngan sach theo toc do chi', () {
      final expenses = [
        for (var d = 1; d <= 27; d++) _expense(DateTime(2026, 9, d), 200000),
      ];
      final result = HabitEngine.financeSuggestions(
        HabitInput(now: now, expenses: expenses, monthlyBudget: 5500000),
      );
      final forecast = _ofType(result, SuggestionType.budgetForecast);
      expect(forecast, isNotNull);
      expect(forecast!.id, 'budget_forecast:2026-09');
    });

    test('khong du bao khi con trong ngan sach', () {
      final expenses = [_expense(DateTime(2026, 9, 3), 500000)];
      final result = HabitEngine.financeSuggestions(
        HabitInput(now: now, expenses: expenses, monthlyBudget: 5000000),
      );
      expect(_ofType(result, SuggestionType.budgetForecast), isNull);
    });

    test('goi y ngan sach tu trung binh cac thang truoc', () {
      final expenses = [
        _expense(DateTime(2026, 7, 10), 4200000),
        _expense(DateTime(2026, 8, 10), 4600000),
      ];
      final result = HabitEngine.financeSuggestions(
        HabitInput(now: now, expenses: expenses),
      );
      final action =
          _ofType(result, SuggestionType.setBudget)!.action as SetBudgetAction;
      expect(action.amount, 4400000);
    });

    test('phat hien khoan chi dinh ky chua ghi thang nay', () {
      final expenses = [
        for (final month in [6, 7, 8])
          _expense(
            DateTime(2026, month, 5),
            3000000,
            category: 'bills',
            note: 'Tiền nhà',
          ),
      ];
      final result = HabitEngine.financeSuggestions(
        HabitInput(now: now, expenses: expenses),
      );
      final action =
          _ofType(result, SuggestionType.recurringExpense)!.action
              as AddExpenseAction;
      expect(action.amount, 3000000);
      expect(action.categoryId, 'bills');

      // Đã ghi trong tháng này thì không gợi ý nữa.
      final paid = HabitEngine.financeSuggestions(
        HabitInput(
          now: now,
          expenses: [
            ...expenses,
            _expense(DateTime(2026, 9, 5), 3000000, note: 'tiền nhà'),
          ],
        ),
      );
      expect(_ofType(paid, SuggestionType.recurringExpense), isNull);
    });

    test('danh muc chi tang dot bien trong tuan', () {
      final expenses = [
        // 4 tuần trước, mỗi tuần 200k ăn uống.
        for (final day in [1, 8, 15, 22])
          _expense(DateTime(2026, 9, day), 200000),
        // Tuần này (từ 28/09) đã 600k.
        _expense(DateTime(2026, 9, 28), 600000),
      ];
      final result = HabitEngine.financeSuggestions(
        HabitInput(now: now, expenses: expenses),
      );
      expect(_ofType(result, SuggestionType.categorySpike), isNotNull);
    });
  });

  group('cong viec', () {
    test('goi y nhac som hon khi hay tre han', () {
      final tasks = [
        for (var i = 0; i < 10; i++)
          _task(
            title: 'Việc $i',
            createdAt: DateTime(2026, 9, i + 1),
            dueDate: DateTime(2026, 9, i + 2, 9),
            // 6/10 việc xong sau hạn.
            completedAt: DateTime(2026, 9, i + 2, i < 6 ? 12 : 8),
          ),
      ];
      final result = HabitEngine.taskSuggestions(
        HabitInput(now: now, tasks: tasks, reminderMinutes: 60),
      );
      final action =
          _ofType(result, SuggestionType.reminderLead)!.action
              as SetReminderAction;
      expect(action.minutes, 180);
    });

    test('khong goi y khi con it du lieu', () {
      final tasks = [
        _task(
          title: 'A',
          createdAt: DateTime(2026, 9, 1),
          dueDate: DateTime(2026, 9, 2),
          completedAt: DateTime(2026, 9, 3),
        ),
      ];
      expect(
        HabitEngine.taskSuggestions(HabitInput(now: now, tasks: tasks)),
        isEmpty,
      );
    });

    test('danh muc hay tre han va nang uu tien viec dang mo', () {
      final tasks = [
        for (var i = 0; i < 5; i++)
          _task(
            title: 'Bài tập $i',
            category: 'study',
            createdAt: DateTime(2026, 9, i + 1),
            dueDate: DateTime(2026, 9, i + 5),
            completedAt: DateTime(2026, 9, i + 7),
          ),
        _task(
          title: 'Ôn thi',
          category: 'study',
          createdAt: DateTime(2026, 9, 27),
          dueDate: DateTime(2026, 10, 2),
        ),
      ];
      final suggestion = _ofType(
        HabitEngine.taskSuggestions(HabitInput(now: now, tasks: tasks)),
        SuggestionType.lateCategory,
      )!;
      expect((suggestion.action as RaisePriorityAction).taskIds, hasLength(1));
    });

    test('phat hien viec tao lai moi tuan', () {
      final tasks = [
        for (final day in [7, 14, 21])
          _task(
            title: 'Họp nhóm',
            createdAt: DateTime(2026, 9, day, 8),
            dueDate: DateTime(2026, 9, day, 15),
            completedAt: DateTime(2026, 9, day, 14),
          ),
        _task(
          title: 'họp nhóm',
          createdAt: DateTime(2026, 9, 28, 8),
          dueDate: DateTime(2026, 9, 28, 15),
        ),
      ];
      final action =
          _ofType(
                HabitEngine.taskSuggestions(HabitInput(now: now, tasks: tasks)),
                SuggestionType.recurringTask,
              )!.action
              as SetRecurrenceAction;
      expect(action.recurrence, 2); // Hàng tuần.
    });
  });

  group('hoc danh muc', () {
    test('hoc tu nhung lan nguoi dung tu chon danh muc', () {
      final history = [
        _expense(now, 45000, note: 'Highland', category: 'food'),
        _expense(now, 50000, note: 'Highland latte', category: 'food'),
        _expense(now, 30000, note: 'Gửi xe', category: 'transport'),
        _expense(now, 200000, note: 'Netflix', category: 'entertainment'),
      ];
      final prediction = CategoryLearner.predict(
        'highland',
        isIncome: false,
        history: history,
      );
      expect(prediction?.categoryId, 'food');
    });

    test('chua du du lieu thi dung tu khoa co san', () {
      expect(
        CategoryLearner.predict('cà phê', isIncome: false, history: const []),
        isNull,
      );
      expect(
        CategoryLearner.guess('cà phê', isIncome: false, history: const []),
        'food',
      );
    });
  });
}
