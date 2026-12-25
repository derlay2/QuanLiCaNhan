import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/assistant_plan.dart';
import 'package:quan_ly_ca_nhan/ai/schedule_chat.dart';
import 'package:quan_ly_ca_nhan/models/task_model.dart';

TaskModel _task(String id, String title, {bool done = false}) => TaskModel(
  id: id,
  title: title,
  createdAt: DateTime(2026, 12, 1),
  dueDate: DateTime(2026, 12, 21, 9),
  isCompleted: done,
);

void main() {
  final tasks = [
    _task('1', 'Họp nhóm'),
    _task('2', 'Nộp báo cáo'),
    _task('3', 'Gọi điện', done: true),
    _task('4', 'Trùng tên'),
    _task('5', 'Trùng tên'),
  ];
  // Nguồn: ngữ cảnh đã gửi cho model cộng với câu hỏi của người dùng.
  const source =
      'Công việc liên quan (2 việc):\nHọp nhóm; Nộp báo cáo\n'
      'Nhắc tôi nộp báo cáo lúc 17h mai';

  AssistantPlan resolve(String raw) =>
      AssistantPlanner.resolve(raw: raw, source: source, tasks: tasks);

  group('câu trả lời', () {
    test('JSON answer bám dữ liệu được giữ nguyên', () {
      final plan = resolve('{"type":"answer","text":"Có 2 việc đang chờ."}');
      expect(plan, isA<AnswerPlan>());
      expect(plan.text, 'Có 2 việc đang chờ.');
    });

    test('giờ bịa trong answer bị từ chối', () {
      final plan = resolve(
        '{"type":"answer","text":"Họp lúc 15:30 chiều nay."}',
      );
      expect(plan, isA<AnswerPlan>());
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('văn bản thường bám dữ liệu vẫn được nhận', () {
      final plan = resolve('Bạn có 2 việc chưa xong.');
      expect(plan.text, 'Bạn có 2 việc chưa xong.');
    });

    test('JSON hỏng hoặc có kèm chữ thừa vẫn lấy được đối tượng', () {
      expect(
        resolve('Đây là kết quả: {"type":"answer","text":"Ổn."} nhé').text,
        'Ổn.',
      );
      expect(
        resolve('{"type":"answer","text":').text,
        AssistantPlanner.refusal,
      );
    });

    test('type lạ hoặc rỗng bị từ chối', () {
      expect(resolve('{"type":"delete_all"}').text, AssistantPlanner.refusal);
      expect(resolve('').text, AssistantPlanner.refusal);
    });
  });

  group('thêm việc', () {
    test(
      'giờ có trong nguồn tạo hành động đúng và có xác nhận do code viết',
      () {
        final plan = resolve(
          '{"type":"add","title":"Nộp báo cáo","dueDate":"2026-12-21 17:00"}',
        );
        expect(plan, isA<ActionPlan>());
        final action = (plan as ActionPlan).action;
        expect(action.kind, ScheduleActionKind.add);
        expect(action.title, 'Nộp báo cáo');
        expect(action.dueDate, DateTime(2026, 12, 21, 17));
        expect(plan.text, 'Thêm "Nộp báo cáo" lúc 21/12 17:00?');
      },
    );

    test('giờ không có trong nguồn bị từ chối', () {
      final plan = resolve(
        '{"type":"add","title":"Nộp báo cáo","dueDate":"2026-12-21 18:00"}',
      );
      expect(plan, isNot(isA<ActionPlan>()));
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('ngày không đọc được bị từ chối', () {
      final plan = resolve(
        '{"type":"add","title":"Nộp báo cáo","dueDate":"ngày mai"}',
      );
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('tên việc trống bị từ chối', () {
      expect(
        resolve('{"type":"add","title":"  "}').text,
        AssistantPlanner.refusal,
      );
    });

    test('không có giờ vẫn tạo được việc không hạn', () {
      final plan = resolve('{"type":"add","title":"Nộp báo cáo"}');
      expect(plan, isA<ActionPlan>());
      expect((plan as ActionPlan).action.dueDate, isNull);
    });
  });

  group('dời và hủy', () {
    test('dời đúng việc khi tên khớp không phân biệt dấu', () {
      final plan = resolve(
        '{"type":"move","taskTitle":"hop nhom","dueDate":"2026-12-21 17:00"}',
      );
      expect(plan, isA<ActionPlan>());
      final action = (plan as ActionPlan).action;
      expect(action.kind, ScheduleActionKind.move);
      expect(action.taskId, '1');
      expect(plan.text, 'Dời "Họp nhóm" sang 21/12 17:00?');
    });

    test('dời mà thiếu giờ bị từ chối', () {
      final plan = resolve('{"type":"move","taskTitle":"Họp nhóm"}');
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('tên không có trong danh sách bị từ chối', () {
      final plan = resolve('{"type":"cancel","taskTitle":"Đi chợ"}');
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('việc đã xong không được hủy', () {
      final plan = resolve('{"type":"cancel","taskTitle":"Gọi điện"}');
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('tên trùng nhiều việc không được hủy', () {
      final plan = resolve('{"type":"cancel","taskTitle":"Trùng tên"}');
      expect(plan.text, AssistantPlanner.refusal);
    });

    test('hủy đúng việc', () {
      final plan = resolve('{"type":"cancel","taskTitle":"Nộp báo cáo"}');
      expect(plan, isA<ActionPlan>());
      expect((plan as ActionPlan).action.kind, ScheduleActionKind.cancel);
      expect(plan.action.taskId, '2');
    });
  });

  group('ghi chi tiêu', () {
    const question = 'ghi 50k tiền cà phê sữa';
    AssistantPlan expense(String raw, {String q = question}) =>
        AssistantPlanner.resolve(
          raw: raw,
          source: 'Chi tiêu tháng này: 280.000đ\n$q',
          tasks: tasks,
          question: q,
        );

    test(
      'danh mục hợp lệ và số tiền có trong câu hỏi tạo khoản chi chờ xác nhận',
      () {
        final plan = expense(
          '{"type":"expense","category":"food","note":"cà phê sữa"}',
        );
        expect(plan, isA<ExpensePlan>());
        final draft = (plan as ExpensePlan).draft;
        expect(draft.amount, 50000);
        expect(draft.categoryId, 'food');
        expect(draft.note, 'cà phê sữa');
        expect(plan.text, contains('Ghi chi tiêu'));
        expect(plan.text, endsWith('?'));
      },
    );

    test('câu hỏi không có số tiền bị từ chối, kể cả khi ngữ cảnh có số', () {
      final plan = expense(
        '{"type":"expense","category":"food","note":"cà phê"}',
        q: 'ghi tiền cà phê hôm nay',
      );
      expect(plan, isA<AnswerPlan>());
    });

    test('danh mục không có trong danh sách chi bị từ chối', () {
      expect(
        expense('{"type":"expense","category":"salary","note":"cà phê"}'),
        isA<AnswerPlan>(),
      );
      expect(
        expense('{"type":"expense","category":"abc","note":"cà phê"}'),
        isA<AnswerPlan>(),
      );
    });

    test('ghi chú có từ không có trong câu hỏi bị từ chối', () {
      final plan = expense(
        '{"type":"expense","category":"food","note":"bún bò huế"}',
      );
      expect(plan, isA<AnswerPlan>());
    });

    test('câu hỏi là khoản thu bị từ chối', () {
      final plan = AssistantPlanner.resolve(
        raw: '{"type":"expense","category":"food","note":"lương"}',
        source: 'lương 15tr',
        tasks: tasks,
        question: 'nhận lương 15tr',
      );
      expect(plan, isA<AnswerPlan>());
    });

    test('không có ghi chú vẫn tạo được khoản chi', () {
      final plan = expense('{"type":"expense","category":"food"}');
      expect(plan, isA<ExpensePlan>());
      expect((plan as ExpensePlan).draft.note, '');
    });

    test('không truyền câu hỏi thì không ghi chi tiêu', () {
      final plan = AssistantPlanner.resolve(
        raw: '{"type":"expense","category":"food","note":"cà phê"}',
        source: 'cà phê 50k',
        tasks: tasks,
      );
      expect(plan, isA<AnswerPlan>());
    });
  });
}
