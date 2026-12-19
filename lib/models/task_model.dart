import 'package:hive/hive.dart';

part 'task_model.g.dart';

@HiveType(typeId: 0)
class TaskModel extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String title;

  @HiveField(2)
  DateTime createdAt;

  @HiveField(3)
  DateTime? dueDate;

  @HiveField(4)
  int priorityScore;

  @HiveField(5)
  bool isCompleted;

  @HiveField(6, defaultValue: 'work')
  String categoryId;

  @HiveField(7, defaultValue: 1)
  int priorityLevel;

  @HiveField(8, defaultValue: 0)
  int recurrenceType;

  /// Id của lần lặp kế tiếp được tạo khi hoàn thành công việc lặp lại.
  @HiveField(9)
  String? nextTaskId;

  @HiveField(10)
  DateTime? completedAt;

  @HiveField(11, defaultValue: '')
  String note;

  @HiveField(12, defaultValue: <SubTask>[])
  List<SubTask> subtasks;

  /// Đường dẫn tuyệt đối tới các tệp đã sao chép vào thư mục của ứng dụng.
  @HiveField(13, defaultValue: <String>[])
  List<String> attachments;

  @HiveField(14, defaultValue: <TaskHistoryEntry>[])
  List<TaskHistoryEntry> history;

  /// `true`: đổ chuông báo thức, `false`: chỉ thông báo, `null`: theo cài đặt
  /// báo thức chung dựa trên mức ưu tiên.
  @HiveField(15)
  bool? useAlarm;

  /// Lần sửa gần nhất, dùng để chọn bản mới hơn khi đồng bộ giữa các máy.
  @HiveField(16)
  DateTime? updatedAt;

  /// Firebase Storage path for each local attachment, in the same order.
  @HiveField(17, defaultValue: <String>[])
  List<String> attachmentStoragePaths;

  /// Giờ kết thúc của khung giờ làm việc (dueDate là giờ bắt đầu). Null với việc
  /// chỉ có một mốc giờ. Dùng để phát hiện trùng giờ và học thói quen.
  @HiveField(18)
  DateTime? endAt;

  /// False only while decoding older Firestore documents without attachment
  /// metadata; it is not persisted in Hive.
  bool attachmentMetadataAvailable;

  TaskModel({
    required this.id,
    required this.title,
    required this.createdAt,
    this.dueDate,
    this.priorityScore = 0,
    this.isCompleted = false,
    this.categoryId = 'work',
    this.priorityLevel = 1,
    this.recurrenceType = 0,
    this.nextTaskId,
    this.completedAt,
    this.note = '',
    List<SubTask>? subtasks,
    List<String>? attachments,
    List<TaskHistoryEntry>? history,
    List<String>? attachmentStoragePaths,
    this.attachmentMetadataAvailable = true,
    this.useAlarm,
    this.updatedAt,
    this.endAt,
  }) : subtasks = subtasks ?? <SubTask>[],
       attachments = attachments ?? <String>[],
       history = history ?? <TaskHistoryEntry>[],
       attachmentStoragePaths = attachmentStoragePaths ?? <String>[];

  int get completedSubtaskCount =>
      subtasks.where((subtask) => subtask.isDone).length;

  TaskModel copy() => TaskModel(
    id: id,
    title: title,
    createdAt: createdAt,
    dueDate: dueDate,
    priorityScore: priorityScore,
    isCompleted: isCompleted,
    categoryId: categoryId,
    priorityLevel: priorityLevel,
    recurrenceType: recurrenceType,
    nextTaskId: nextTaskId,
    completedAt: completedAt,
    note: note,
    subtasks: subtasks.map((subtask) => subtask.copy()).toList(),
    attachments: List.of(attachments),
    history: List.of(history),
    attachmentStoragePaths: List.of(attachmentStoragePaths),
    attachmentMetadataAvailable: attachmentMetadataAvailable,
    useAlarm: useAlarm,
    updatedAt: updatedAt,
    endAt: endAt,
  );
}

@HiveType(typeId: 1)
class SubTask {
  @HiveField(0)
  String title;

  @HiveField(1, defaultValue: false)
  bool isDone;

  SubTask({required this.title, this.isDone = false});

  SubTask copy() => SubTask(title: title, isDone: isDone);
}

@HiveType(typeId: 2)
class TaskHistoryEntry {
  @HiveField(0)
  final DateTime at;

  @HiveField(1)
  final String description;

  const TaskHistoryEntry({required this.at, required this.description});
}
