import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/assistant_plan.dart';
import 'package:quan_ly_ca_nhan/ai/life_assistant.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

// Sinh bộ 30 câu kiểm tra tự nhiên cho trợ lý trên máy.
// Chạy: flutter test tool/generate_handwritten_cases_test.dart
// Ghi ra benchmark/assistant_dataset/handwritten_test.jsonl.
// Mỗi câu có đáp án chuẩn (gold). Đáp án được kiểm tra lại bằng AssistantPlanner.

const _outFile = 'benchmark/assistant_dataset/handwritten_test.jsonl';
const _instruction = AssistantPlanner.instruction;
final _now = DateTime(2026, 12, 20, 8);

TaskModel _t(String id, String title, DateTime? due, {bool done = false}) =>
    TaskModel(
      id: id,
      title: title,
      createdAt: DateTime(2026, 12, 1),
      dueDate: due,
      isCompleted: done,
    );

/// Danh sách việc dùng chung cho cả 30 câu.
final _tasks = [
  _t('1', 'Họp nhóm', DateTime(2026, 12, 21, 10)),
  _t('2', 'Nộp báo cáo', DateTime(2026, 12, 21, 17)),
  _t('3', 'Đi chợ', DateTime(2026, 12, 20, 18)),
  _t('4', 'Gọi mẹ', null),
  _t('5', 'Đọc sách', DateTime(2026, 12, 22, 20)),
  _t('6', 'Gặp khách hàng', DateTime(2026, 12, 23, 9, 30)),
  _t('7', 'Tập gym', DateTime(2026, 12, 20, 6)),
  _t('8', 'Nộp bài tập', DateTime(2026, 12, 19, 22), done: true),
];

String _dateStr(int day, int hour, int minute) =>
    '2026-12-${day.toString().padLeft(2, '0')} '
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

class _Case {
  const _Case(this.question, this.type, [this.title, this.dueDate]);

  final String question;

  /// add, move, cancel hoặc answer.
  final String type;
  final String? title;
  final String? dueDate;

  Map<String, Object?> get gold => {
    'type': type,
    if (type == 'add') 'title': title,
    if (type == 'move' || type == 'cancel') 'taskTitle': title,
    if (type == 'add' || type == 'move') 'dueDate': dueDate,
  };
}

final _cases = [
  // Thêm việc (8)
  _Case(
    'nhắc tôi gọi mẹ lúc 19h tối nay',
    'add',
    'Gọi mẹ',
    _dateStr(20, 19, 0),
  ),
  _Case(
    'thêm mua quà sinh nhật vào 15h ngày kia',
    'add',
    'Mua quà sinh nhật',
    _dateStr(22, 15, 0),
  ),
  _Case(
    'đặt lịch đóng học phí mai lúc 8h30',
    'add',
    'Đóng học phí',
    _dateStr(21, 8, 30),
  ),
  _Case(
    'ngày mai 7h sáng nhắc tôi tập gym',
    'add',
    'Tập gym',
    _dateStr(21, 7, 0),
  ),
  _Case(
    'cho tôi thêm việc nộp bài tập lúc 14h hôm nay',
    'add',
    'Nộp bài tập',
    _dateStr(20, 14, 0),
  ),
  _Case(
    'nhớ giúp tôi ôn thi giữa kỳ vào 20h ngày mai',
    'add',
    'Ôn thi giữa kỳ',
    _dateStr(21, 20, 0),
  ),
  _Case('thêm dọn phòng', 'add', 'Dọn phòng', null),
  _Case(
    'tạo việc viết kế hoạch tuần lúc 9h hôm nay',
    'add',
    'Viết kế hoạch tuần',
    _dateStr(20, 9, 0),
  ),

  // Dời việc (8)
  _Case('dời họp nhóm sang 15h mai', 'move', 'Họp nhóm', _dateStr(21, 15, 0)),
  _Case(
    'chuyển nộp báo cáo sang 9h sáng mai',
    'move',
    'Nộp báo cáo',
    _dateStr(21, 9, 0),
  ),
  _Case(
    'dời đi chợ sang 17h30 hôm nay',
    'move',
    'Đi chợ',
    _dateStr(20, 17, 30),
  ),
  _Case(
    'đổi giờ gặp khách hàng thành 14h ngày kia',
    'move',
    'Gặp khách hàng',
    _dateStr(22, 14, 0),
  ),
  _Case(
    'dời đọc sách sang 21h hôm nay',
    'move',
    'Đọc sách',
    _dateStr(20, 21, 0),
  ),
  _Case('hop nhom doi sang 16h mai', 'move', 'Họp nhóm', _dateStr(21, 16, 0)),
  _Case(
    'chuyển việc tập gym sang 7h ngày mai',
    'move',
    'Tập gym',
    _dateStr(21, 7, 0),
  ),
  _Case(
    'dời nộp báo cáo sang 10h ngày kia',
    'move',
    'Nộp báo cáo',
    _dateStr(22, 10, 0),
  ),

  // Hủy việc (5)
  _Case('hủy việc gọi mẹ', 'cancel', 'Gọi mẹ'),
  _Case('bỏ việc đi chợ đi', 'cancel', 'Đi chợ'),
  _Case('xóa việc họp nhóm giúp tôi', 'cancel', 'Họp nhóm'),
  _Case('hủy gặp khách hàng', 'cancel', 'Gặp khách hàng'),
  _Case('không cần đọc sách nữa, hủy đi', 'cancel', 'Đọc sách'),

  // Hỏi đáp (9): trong đó có câu không có đáp án trong dữ liệu.
  _Case('hủy việc đã làm xong rồi', 'answer'),
  _Case('việc nào quá hạn?', 'answer'),
  _Case('hôm nay tôi có việc gì?', 'answer'),
  _Case('ngày mai có những việc gì?', 'answer'),
  _Case('nên làm gì trước?', 'answer'),
  _Case('họp nhóm lúc mấy?', 'answer'),
  _Case('thời tiết hôm nay thế nào?', 'answer'),
  _Case('bạn là ai?', 'answer'),
  _Case('tôi còn bao nhiêu việc?', 'answer'),
];

void main() {
  test('sinh bộ 30 câu kiểm tra tự nhiên', () {
    expect(_cases.length, 30);
    final lines = <String>[];
    for (var i = 0; i < _cases.length; i++) {
      final c = _cases[i];
      final context = LifeAssistant.contextFor(
        // Dữ liệu giống lúc app chạy; không có chi tiêu.
        _lifeData(),
        c.question,
      );
      final prompt = AssistantPlanner.promptFor(c.question, context, _now);
      final gold = c.gold;

      // Đáp án hành động phải được code chấp nhận, nếu không thì câu test sai.
      if (c.type != 'answer') {
        final plan = AssistantPlanner.resolve(
          raw: jsonEncode({'type': c.type, ...gold}),
          source: '$context\n${c.question}',
          tasks: _tasks,
        );
        expect(
          plan,
          isA<ActionPlan>(),
          reason: 'đáp án chuẩn bị code từ chối: ${c.question}',
        );
      }

      lines.add(
        jsonEncode({
          'id': i + 1,
          'question': c.question,
          'messages': [
            {'role': 'system', 'content': _instruction},
            {'role': 'user', 'content': prompt},
          ],
          'gold': gold,
        }),
      );
    }
    File(_outFile).writeAsStringSync('${lines.join('\n')}\n');
  });
}

LifeData _lifeData() => LifeData(tasks: _tasks, expenses: const [], now: _now);
