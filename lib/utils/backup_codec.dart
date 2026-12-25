import 'dart:convert';

import '../ai/health_coach.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';

/// Dữ liệu sao lưu đã giải mã.
class BackupData {
  const BackupData({
    required this.tasks,
    required this.expenses,
    required this.exportedAt,
    this.monthlyBudget = 0,
    this.healthProfile,
    this.habits = const [],
  });

  final List<TaskModel> tasks;
  final List<ExpenseModel> expenses;
  final DateTime exportedAt;

  /// 0 là chưa đặt, hoặc tệp của bản app cũ chưa có phần này.
  final int monthlyBudget;
  final HealthProfile? healthProfile;
  final List<BackupHabit> habits;
}

typedef BackupHabit = ({String id, String name, Set<String> days});

/// Tệp sao lưu không đúng định dạng hoặc không đọc được.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Mã hóa và giải mã tệp sao lưu JSON (công việc, chi tiêu, ngân sách, hồ sơ
/// sức khỏe và thói quen). Tệp không được mã hóa.
///
/// Tệp không chứa tệp đính kèm: đường dẫn tệp chỉ có nghĩa trên máy gốc.
/// Mỗi mục có trường `updatedAt` để khi khôi phục chọn bản mới hơn.
class BackupCodec {
  BackupCodec._();

  static const format = 'quan_ly_ca_nhan.backup';
  static const version = 1;

  static String encode({
    required List<TaskModel> tasks,
    required List<ExpenseModel> expenses,
    int monthlyBudget = 0,
    HealthProfile? healthProfile,
    List<BackupHabit> habits = const [],
    DateTime? now,
  }) {
    final document = {
      'format': format,
      'version': version,
      'exportedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'tasks': [for (final task in tasks) _taskToJson(task)],
      'expenses': [for (final expense in expenses) _expenseToJson(expense)],
      if (monthlyBudget > 0) 'monthlyBudget': monthlyBudget,
      if (healthProfile != null) 'healthProfile': _healthToJson(healthProfile),
      'habits': [
        for (final habit in habits)
          {'id': habit.id, 'name': habit.name, 'days': habit.days.toList()},
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(document);
  }

  /// Ném [BackupFormatException] nếu tệp sai định dạng, sai phiên bản, hoặc
  /// có mục thiếu trường bắt buộc. Không khôi phục một phần.
  static BackupData decode(String content) {
    final Object? root;
    try {
      root = jsonDecode(content);
    } on FormatException {
      throw const BackupFormatException('Tệp không phải JSON hợp lệ.');
    }
    if (root is! Map<String, dynamic> || root['format'] != format) {
      throw const BackupFormatException(
        'Tệp này không phải bản sao lưu của ứng dụng.',
      );
    }
    if (root['version'] != version) {
      throw BackupFormatException(
        'Phiên bản sao lưu ${root['version']} chưa được hỗ trợ.',
      );
    }
    try {
      return BackupData(
        exportedAt: _parse(root['exportedAt'] as String),
        tasks: [
          for (final item in root['tasks'] as List<dynamic>)
            _taskFromJson(item as Map<String, dynamic>),
        ],
        expenses: [
          for (final item in root['expenses'] as List<dynamic>)
            _expenseFromJson(item as Map<String, dynamic>),
        ],
        monthlyBudget: root['monthlyBudget'] as int? ?? 0,
        healthProfile: root['healthProfile'] == null
            ? null
            : _healthFromJson(root['healthProfile'] as Map<String, dynamic>),
        habits: [
          for (final item in root['habits'] as List<dynamic>? ?? const [])
            (
              // Mã là thời điểm tạo, màn Thói quen xếp theo số này.
              id: '${int.parse((item as Map<String, dynamic>)['id'] as String)}',
              name: item['name'] as String,
              days: {...(item['days'] as List<dynamic>).cast<String>()},
            ),
        ],
      );
    } on BackupFormatException {
      rethrow;
    } catch (_) {
      throw const BackupFormatException(
        'Tệp sao lưu bị hỏng hoặc thiếu dữ liệu.',
      );
    }
  }

  static Map<String, Object?> _taskToJson(TaskModel task) => {
    'id': task.id,
    'title': task.title,
    'createdAt': _iso(task.createdAt),
    'dueDate': _isoOrNull(task.dueDate),
    'endAt': _isoOrNull(task.endAt),
    'priorityScore': task.priorityScore,
    'isCompleted': task.isCompleted,
    'categoryId': task.categoryId,
    'priorityLevel': task.priorityLevel,
    'recurrenceType': task.recurrenceType,
    'nextTaskId': task.nextTaskId,
    'completedAt': _isoOrNull(task.completedAt),
    'note': task.note,
    'subtasks': [
      for (final subtask in task.subtasks)
        {'title': subtask.title, 'isDone': subtask.isDone},
    ],
    'history': [
      for (final entry in task.history)
        {'at': _iso(entry.at), 'description': entry.description},
    ],
    'useAlarm': task.useAlarm,
    'updatedAt': _isoOrNull(task.updatedAt),
  };

  static TaskModel _taskFromJson(Map<String, dynamic> json) => TaskModel(
    id: json['id'] as String,
    title: json['title'] as String,
    createdAt: _parse(json['createdAt'] as String),
    dueDate: _dateOrNull(json['dueDate']),
    endAt: _dateOrNull(json['endAt']),
    priorityScore: json['priorityScore'] as int? ?? 0,
    isCompleted: json['isCompleted'] as bool? ?? false,
    categoryId: json['categoryId'] as String? ?? 'work',
    priorityLevel: json['priorityLevel'] as int? ?? 1,
    recurrenceType: json['recurrenceType'] as int? ?? 0,
    nextTaskId: json['nextTaskId'] as String?,
    completedAt: _dateOrNull(json['completedAt']),
    note: json['note'] as String? ?? '',
    subtasks: [
      for (final item in (json['subtasks'] as List<dynamic>? ?? const []))
        SubTask(
          title: (item as Map<String, dynamic>)['title'] as String,
          isDone: item['isDone'] as bool? ?? false,
        ),
    ],
    history: [
      for (final item in (json['history'] as List<dynamic>? ?? const []))
        TaskHistoryEntry(
          at: _parse((item as Map<String, dynamic>)['at'] as String),
          description: item['description'] as String,
        ),
    ],
    useAlarm: json['useAlarm'] as bool?,
    updatedAt: _dateOrNull(json['updatedAt']),
  );

  static Map<String, Object?> _expenseToJson(ExpenseModel expense) => {
    'id': expense.id,
    'amount': expense.amount,
    'isIncome': expense.isIncome,
    'categoryId': expense.categoryId,
    'note': expense.note,
    'date': _iso(expense.date),
    'createdAt': _iso(expense.createdAt),
    'updatedAt': _isoOrNull(expense.updatedAt),
  };

  static ExpenseModel _expenseFromJson(Map<String, dynamic> json) =>
      ExpenseModel(
        id: json['id'] as String,
        amount: json['amount'] as int,
        isIncome: json['isIncome'] as bool? ?? false,
        categoryId: json['categoryId'] as String,
        note: json['note'] as String? ?? '',
        date: _parse(json['date'] as String),
        createdAt: _parse(json['createdAt'] as String),
        updatedAt: _dateOrNull(json['updatedAt']),
      );

  static Map<String, Object?> _healthToJson(HealthProfile profile) => {
    'heightCm': profile.heightCm,
    'weightKg': profile.weightKg,
    'age': profile.age,
    'gender': profile.gender.name,
    'goal': profile.goal.name,
    'level': profile.level.name,
    'daysPerWeek': profile.daysPerWeek,
    'sessionMinutes': profile.sessionMinutes,
    'equipment': profile.equipment.name,
    'movementLimit': profile.movementLimit.name,
  };

  static HealthProfile _healthFromJson(Map<String, dynamic> json) =>
      HealthProfile(
        heightCm: (json['heightCm'] as num).toDouble(),
        weightKg: (json['weightKg'] as num).toDouble(),
        age: json['age'] as int,
        gender: HealthGender.values.byName(json['gender'] as String),
        goal: FitnessGoal.values.byName(json['goal'] as String),
        level: FitnessLevel.values.byName(json['level'] as String),
        daysPerWeek: json['daysPerWeek'] as int,
        sessionMinutes: json['sessionMinutes'] as int,
        equipment: ExerciseEquipment.values.byName(json['equipment'] as String),
        movementLimit: MovementLimit.values.byName(
          json['movementLimit'] as String,
        ),
      );

  static String _iso(DateTime value) => value.toUtc().toIso8601String();

  static String? _isoOrNull(DateTime? value) =>
      value == null ? null : _iso(value);

  static DateTime? _dateOrNull(Object? value) =>
      value == null ? null : _parse(value as String);

  /// Tệp lưu giờ UTC; đọc lại đổi về giờ địa phương để so sánh hạn đúng.
  static DateTime _parse(String value) => DateTime.parse(value).toLocal();
}
