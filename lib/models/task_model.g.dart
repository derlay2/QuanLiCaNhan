// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'task_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class TaskModelAdapter extends TypeAdapter<TaskModel> {
  @override
  final int typeId = 0;

  @override
  TaskModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return TaskModel(
      id: fields[0] as String,
      title: fields[1] as String,
      createdAt: fields[2] as DateTime,
      dueDate: fields[3] as DateTime?,
      priorityScore: fields[4] as int,
      isCompleted: fields[5] as bool,
      categoryId: fields[6] == null ? 'work' : fields[6] as String,
      priorityLevel: fields[7] == null ? 1 : fields[7] as int,
      recurrenceType: fields[8] == null ? 0 : fields[8] as int,
      nextTaskId: fields[9] as String?,
      completedAt: fields[10] as DateTime?,
      note: fields[11] == null ? '' : fields[11] as String,
      subtasks: fields[12] == null
          ? []
          : (fields[12] as List?)?.cast<SubTask>(),
      attachments: fields[13] == null
          ? []
          : (fields[13] as List?)?.cast<String>(),
      history: fields[14] == null
          ? []
          : (fields[14] as List?)?.cast<TaskHistoryEntry>(),
      attachmentStoragePaths: fields[17] == null
          ? []
          : (fields[17] as List?)?.cast<String>(),
      useAlarm: fields[15] as bool?,
      updatedAt: fields[16] as DateTime?,
      endAt: fields[18] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, TaskModel obj) {
    writer
      ..writeByte(19)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.createdAt)
      ..writeByte(3)
      ..write(obj.dueDate)
      ..writeByte(4)
      ..write(obj.priorityScore)
      ..writeByte(5)
      ..write(obj.isCompleted)
      ..writeByte(6)
      ..write(obj.categoryId)
      ..writeByte(7)
      ..write(obj.priorityLevel)
      ..writeByte(8)
      ..write(obj.recurrenceType)
      ..writeByte(9)
      ..write(obj.nextTaskId)
      ..writeByte(10)
      ..write(obj.completedAt)
      ..writeByte(11)
      ..write(obj.note)
      ..writeByte(12)
      ..write(obj.subtasks)
      ..writeByte(13)
      ..write(obj.attachments)
      ..writeByte(14)
      ..write(obj.history)
      ..writeByte(15)
      ..write(obj.useAlarm)
      ..writeByte(16)
      ..write(obj.updatedAt)
      ..writeByte(17)
      ..write(obj.attachmentStoragePaths)
      ..writeByte(18)
      ..write(obj.endAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class SubTaskAdapter extends TypeAdapter<SubTask> {
  @override
  final int typeId = 1;

  @override
  SubTask read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SubTask(
      title: fields[0] as String,
      isDone: fields[1] == null ? false : fields[1] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, SubTask obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.title)
      ..writeByte(1)
      ..write(obj.isDone);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SubTaskAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class TaskHistoryEntryAdapter extends TypeAdapter<TaskHistoryEntry> {
  @override
  final int typeId = 2;

  @override
  TaskHistoryEntry read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return TaskHistoryEntry(
      at: fields[0] as DateTime,
      description: fields[1] as String,
    );
  }

  @override
  void write(BinaryWriter writer, TaskHistoryEntry obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.at)
      ..writeByte(1)
      ..write(obj.description);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskHistoryEntryAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
