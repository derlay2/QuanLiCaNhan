import '../database/expense_db.dart';
import '../models/expense_model.dart';
import '../models/task_model.dart';
import '../utils/expense_options.dart';
import '../utils/quick_schedule_command.dart';
import '../utils/task_options.dart';
import '../utils/voice_task_parser.dart';
import '../utils/vietnamese_text.dart';
import 'category_learner.dart';
import 'life_assistant.dart';
import 'personal_head.dart';
import 'personal_memory.dart';
import 'sentence_model.dart';
import 'task_assistant.dart';
import 'task_categorizer.dart';
import 'task_search.dart';

/// Hành động mà trợ lý đề xuất. Chỉ thực hiện khi người dùng bấm xác nhận.
enum ScheduleActionKind { add, move, cancel, money }

class ScheduleAction {
  const ScheduleAction({
    required this.kind,
    required this.title,
    this.dueDate,
    this.endAt,
    this.dueDates = const [],
    this.recurrence = TaskRecurrence.none,
    this.taskId,
    this.categoryId,
    this.money,
  });

  final ScheduleActionKind kind;
  final String title;
  final DateTime? dueDate;
  final DateTime? endAt;

  /// Mỗi ngày tạo một việc khi câu nói nhiều thứ. Rỗng khi chỉ có một ngày.
  final List<DateTime> dueDates;
  final TaskRecurrence recurrence;
  final String? taskId;

  /// Danh mục tự đoán từ nội dung khi thêm việc. `null` nghĩa là mặc định.
  final String? categoryId;

  /// Khoản thu hoặc chi cần ghi, chỉ có khi [kind] là `money`.
  final ParsedExpense? money;

  /// Nhãn ý định tương ứng trong [SentenceModel].
  String get intent => switch (kind) {
    ScheduleActionKind.add => 'add_task',
    ScheduleActionKind.move => 'move_task',
    ScheduleActionKind.cancel => 'cancel_task',
    ScheduleActionKind.money => money!.isIncome ? 'income' : 'expense',
  };
}

class ScheduleReply {
  const ScheduleReply({
    required this.text,
    this.action,
    this.choices = const [],
  });

  final String text;
  final ScheduleAction? action;

  /// Các ý định để người dùng chọn, khi app không đủ chắc để tự đề nghị.
  final List<String> choices;
}

/// Trợ lý trên màn hình chính: đặt lịch, dời hoặc hủy việc và tóm tắt theo khoảng
/// thời gian. Luật xử lý câu đúng mẫu; câu không theo mẫu thì mạng nơ-ron
/// ([SentenceModel]) đoán ý định. Ngày giờ, số tiền và tên việc luôn lấy từ câu
/// gốc hoặc dữ liệu thật, nên không bịa lịch.
class ScheduleChat {
  ScheduleChat._();

  static const _weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];

  /// "nộp báo cáo rồi", "học xong" kể việc đã làm, không phải việc cần thêm.
  static final _alreadyDone = RegExp(r' (roi|xong)(?= )');

  static final _commandVerb = RegExp(r'^(them|tao|huy|xoa)(\s|$)');

  /// Câu thêm lịch nhắc chỉ có từ lệnh, không có nội dung: "thêm lịch nhắc".
  static final _reminderIntent = RegExp(r'^(them|tao|dat|ghi|nhac)(\s|$)');

  static const helpText =
      'Mình có thể giúp bạn:\n'
      '• Đặt lịch: "Thêm Nộp báo cáo mai 17h"\n'
      '• Dời việc: "Dời Nộp báo cáo sang thứ sáu"\n'
      '• Hủy việc: "Hủy Họp nhóm"\n'
      '• Ghi tiền: "Sáng nay cà phê 35k"\n'
      '• Tóm tắt: "Tuần này có gì?", "3 ngày tới"\n'
      '• Tìm: "Tìm vẽ biểu đồ", "Chiều nay có gì?", "15h mai có gì?"\n'
      '• Hỏi nhanh: "Việc nào quá hạn?", "Hôm nay có việc gì?"';

  /// Câu bắt đầu bằng động từ lệnh thì luật xử lý, mạng nơ-ron không xét tới.
  static bool isCommand(String input) =>
      _commandVerb.hasMatch(foldVietnamese(input)) ||
      QuickScheduleCommandParser.isMove(input);

  /// [data] và [history] chỉ cần khi test; app để trống và dữ liệu được đọc từ máy.
  ///
  /// [correctIntent] là ý định người dùng vừa chỉ ra sau khi app hiểu sai. Câu đã
  /// từng được sửa thì app tự dùng lại ý định đó.
  static ScheduleReply reply(
    String input,
    List<TaskModel> tasks, {
    DateTime? now,
    LifeData? data,
    Iterable<ExpenseModel>? history,
    String? correctIntent,
  }) {
    final current = now ?? DateTime.now();
    var question = input.trim();
    if (question.isEmpty) {
      return const ScheduleReply(text: helpText);
    }
    final told =
        correctIntent ??
        PersonalMemory.correction(PersonalMemory.intentHead, question);
    if (told != null && told != 'ask') {
      return _asTold(told, question, tasks, current, history);
    }
    // Câu hỏi gõ thiếu dấu hỏi ("chiều nay rảnh không"): mạng nơ-ron nhận ra,
    // thêm lại dấu hỏi để không bị hiểu là việc cần thêm.
    final first = Personalizer.intent(question);
    if (told == 'ask' ||
        (VietnameseWords(question).contains('có nên') &&
            !ExpenseTextParser.mentionsMoney(question)) ||
        (first != null && first.label == 'ask' && first.confidence >= 0.8)) {
      question = question.endsWith('?') ? question : '$question?';
    }

    // 0. Câu thêm lịch nhắc nhưng thiếu nội dung: hỏi lại, không tạo gì.
    final folded = ' ${foldVietnamese(question)} ';
    if (told == null &&
        _reminderIntent.hasMatch(foldVietnamese(question)) &&
        VoiceTaskParser.parse(question, now: current).title.trim().isEmpty) {
      return const ScheduleReply(
        text: 'Bạn muốn nhắc việc gì? Ví dụ: "nộp báo cáo mai 17h".',
      );
    }

    // 1. Lệnh có tiền tố: thêm, dời, hủy.
    final command = QuickScheduleCommandParser.parse(
      question,
      tasks,
      now: current,
    );
    // Câu bắt đầu bằng động từ lệnh nhưng không hợp lệ (ví dụ hủy việc không có)
    // vẫn trả lời bằng thông báo lỗi, không chuyển sang hỏi đáp.
    if (told == null && (command.isValid || isCommand(question))) {
      return _fromCommand(command);
    }

    // "Tìm vẽ biểu đồ", "Chiều nay có gì?": tìm trong tên, việc con, ghi chú,
    // hoặc theo buổi, theo giờ.
    if (told == null) {
      final found = TaskSearch.answer(question, tasks, now: current);
      if (found != null) {
        return ScheduleReply(text: found);
      }
      final missing = LifeAssistant.isFinanceQuestion(question)
          ? null
          : TaskSearch.missing(question, now: current);
      if (missing != null) {
        return _notFound(question, missing, current);
      }
    }

    // "Đừng hủy họp nhóm": mạng nơ-ron rất chắc đây là lệnh hủy, vì dữ liệu học
    // không có câu phủ định. Luật chặn trước.
    final kept = _looksLikeQuestion(folded) ? null : _refused(question, tasks);
    if (kept != null) {
      return kept;
    }
    final fact = _notATask(question, current);
    if (fact != null) {
      return ScheduleReply(text: fact);
    }

    // "Chưa trả tiền điện 500k", "suýt mua áo 300k": tiền còn nguyên. Có ngày
    // sắp tới thì là việc cần làm, luật sau xử lý.
    if (!_looksLikeQuestion(folded) &&
        !_reminderIntent.hasMatch(foldVietnamese(question)) &&
        ExpenseTextParser.mentionsMoney(question) &&
        ExpenseTextParser.isNotPaidYet(question) &&
        _namedIn(question, tasks).isEmpty &&
        !_isUpcoming(question, current)) {
      return const ScheduleReply(
        text:
            'Khoản này chưa chi nên mình chưa ghi. Khi tiền đã trả thật, bạn '
            'nhắn lại nhé, ví dụ "trả tiền điện 500k".',
      );
    }

    // "Chị Lan chuyển cho mình 300k", "chuyển khoản cho mẹ 1tr": ai đưa tiền cho
    // ai đã rõ, không cần đoán.
    if (!_looksLikeQuestion(folded)) {
      final money = ExpenseTextParser.parse(question, now: current);
      final clear = money.isReceived || money.isSent
          ? _money(question, current, history, looksIncome: money.isIncome)
          : null;
      if (clear != null) {
        return clear;
      }
    }

    // Câu không theo mẫu lệnh: mạng nơ-ron đoán ý định, luật đọc chi tiết.
    final guess = _looksLikeQuestion(folded)
        ? null
        : Personalizer.intent(question);
    final intent =
        guess == null || guess.confidence < SentenceModel.minConfidence
        ? null
        : guess.label;
    final guessed = switch (intent) {
      'expense' || 'income' => _money(
        question,
        current,
        history,
        looksIncome: intent == 'income',
      ),
      'move_task' => _change(question, tasks, current, isMove: true),
      'cancel_task' => _change(question, tasks, current, isMove: false),
      _ => null,
    };
    if (guessed != null) {
      return guessed;
    }

    // 2. "Tuần này tôi chi bao nhiêu?" là hỏi chi tiêu, không phải xem lịch.
    // Chỉ đọc kho dữ liệu khi câu hỏi thật sự cần.
    late final life = data ?? LifeData.load(tasks, now: current);
    if (LifeAssistant.isFinanceQuestion(question)) {
      final answer = LifeAssistant.answerDirectly(question, life);
      if (answer != null) {
        return ScheduleReply(text: answer);
      }
    }

    // "Mấy ngày nữa tới họp nhóm?" hỏi một việc, không phải xin tóm tắt.
    if (TaskAssistant.asksCountdown(question)) {
      final answer = TaskAssistant.answerDirectly(
        question,
        tasks,
        now: current,
      );
      if (answer != null) {
        return ScheduleReply(text: answer);
      }
    }

    // 3. Tóm tắt theo tuần hoặc theo số ngày tới.
    final range = _asksForSummary(folded)
        ? _summaryRange(folded, current)
        : null;
    if (range != null) {
      return ScheduleReply(
        text: rangeSummary(tasks, range.$1, range.$2, now: current),
      );
    }

    // 4. Câu hỏi nhanh: quá hạn, hôm nay, ngày mai, chi tiêu, sức khỏe.
    final direct = LifeAssistant.answerDirectly(question, life);
    if (direct != null) {
      return ScheduleReply(text: direct);
    }

    // 5. Câu không có tiền tố nhưng có thời gian rõ: đề nghị thêm việc.
    if (!_looksLikeQuestion(folded)) {
      final parsed = VoiceTaskParser.parse(
        _afterDonePart(question, current),
        now: current,
      );
      if (parsed.dueDate == null && parsed.warning != null) {
        return ScheduleReply(text: _sentence(parsed.warning!));
      }
      if (parsed.dueDate != null && parsed.title.trim().isEmpty) {
        return ScheduleReply(
          text: 'Bạn muốn thêm việc gì vào ${_shortDate(parsed.dueDate!)}?',
        );
      }
      if (parsed.dueDate != null && parsed.title.trim().isNotEmpty) {
        return _isStory(question, parsed.title)
            ? _storyReply
            : intent == 'other' || SentenceModel.isTelling(question)
            ? _maybeStoryReply
            : _addReply(parsed);
      }
    }

    // Hỏi giờ của một việc không có trong danh sách.
    if (TaskAssistant.asksWhen(question)) {
      return const ScheduleReply(
        text:
            'Mình không thấy việc nào khớp tên đó. Bạn thử gõ đúng tên việc '
            'nhé.',
      );
    }

    // Việc không nói ngày giờ: luật không nhận ra, mạng nơ-ron thì có thể.
    if (guess?.label == 'add_task' &&
        guess!.confidence >= 0.5 &&
        !_alreadyDone.hasMatch(folded)) {
      final parsed = VoiceTaskParser.parse(question, now: current);
      if (parsed.title.trim().isNotEmpty) {
        return _isStory(question, parsed.title)
            ? _storyReply
            : SentenceModel.isTelling(question)
            ? _maybeStoryReply
            : _addReply(parsed);
      }
    }
    // "Cô Ba 45k": mạng nơ-ron không biết Cô Ba là ai, nhưng người dùng đã ghi
    // khoản chi ở đó rồi.
    final spent = _looksLikeQuestion(folded)
        ? null
        : _money(question, current, history, looksIncome: false, known: true);
    if (spent != null) {
      return spent;
    }
    if (intent == 'other') {
      return const ScheduleReply(text: _offTopic);
    }
    return const ScheduleReply(text: helpText);
  }

  static const _changeVerbs = [
    'hủy', 'huỷ', 'dời', 'hoãn', 'lùi', 'đổi', 'chuyển', 'xóa', 'xoá', 'bỏ', //
  ];
  static const _negations = [
    'đừng', 'không', 'ko', 'khỏi', 'chớ', 'chưa', 'chẳng', 'chả', 'khoan', //
    'cấm', 'đâu', 'sao',
  ];

  /// Từ đệm giữa phủ định và động từ: "không cần phải hủy".
  static const _negationFillers = [
    'có', 'bị', 'cần', 'phải', 'muốn', 'nên', 'được', 'thể', 'định', 'hãy', //
    'mà', 'vội', 'là', 'ai', 'lại', 'tự', 'nhiên',
  ];

  /// "Ai bảo hủy ...", "ai nói là bỏ ...".
  static const _saying = ['bảo', 'nói', 'kêu', 'biểu', 'đòi', 'cho', 'dặn'];
  static const _keeping = [
    'giữ nguyên', 'giữ lại', 'giữ lịch', 'vẫn giữ', 'như cũ', 'vẫn diễn ra', //
    'vẫn họp', 'vẫn như',
  ];

  /// "bỏ quên", "chuyển khoản" không phải đổi lịch.
  static const _notAChange = ['lỡ', 'quên', 'sót', 'khoản', 'tiền', 'ý'];

  /// Câu bảo đừng hủy, đừng dời. `null` khi câu không có ý đó.
  static ScheduleReply? _refused(String question, List<TaskModel> tasks) {
    final words = VietnameseWords(question).words;
    final hasMarks = hasVietnameseMarks(question);
    // Câu có dấu thì "Huy" là tên người, không phải "hủy" gõ thiếu dấu.
    bool isOneOf(int index, List<String> expected) =>
        index >= 0 &&
        index < words.length &&
        (expected.contains(words[index]) ||
            (!hasMarks && expected.map(foldVietnamese).contains(words[index])));

    final refused = <String>[];
    var wanted = false;
    for (var i = 0; i < words.length; i++) {
      if (!isOneOf(i, _changeVerbs) || isOneOf(i + 1, _notAChange)) {
        continue;
      }
      var before = i - 1;
      while (isOneOf(before, _negationFillers)) {
        before--;
      }
      final who = isOneOf(before, _saying) ? before - 1 : -1;
      if (isOneOf(before, _negations) ||
          isOneOf(who, const ['ai']) ||
          isOneOf(i + 1, const ['gì', 'đâu'])) {
        refused.add(words[i]);
      } else {
        wanted = true;
      }
    }
    // "Họp nhóm vẫn giữ nguyên" không có động từ hủy hay dời nào.
    final keeps = !wanted && VietnameseWords(question).containsAny(_keeping);
    if (refused.isEmpty && !keeps) {
      return null;
    }
    final matches = _namedIn(question, tasks);
    if (refused.isEmpty && matches.length != 1) {
      return null;
    }
    if (matches.length != 1) {
      // "Đừng bỏ thuốc" không nói về việc nào trong danh sách.
      return wanted || refused.every((verb) => foldVietnamese(verb) == 'bo')
          ? null
          : const ScheduleReply(text: 'Được, mình không hủy hay dời việc nào.');
    }
    final task = matches.single;
    if (wanted) {
      return ScheduleReply(
        text: 'Bạn muốn làm gì với "${task.title}"?',
        choices: const ['move_task', 'cancel_task'],
      );
    }
    final due = task.dueDate;
    return ScheduleReply(
      text:
          'Được, mình giữ nguyên "${task.title}"'
          '${due == null ? '' : ' lúc ${_formatSpan(due, task.endAt)}'}.',
    );
  }

  static final _bodyFact = RegExp(
    r'^(?:(?:hom nay|sang nay|minh|toi|em|hien|dang|gio|can) )*'
    r'(?:(?:can )?nang (?:khoang |hon |gan )?\d+(?:[.,]\d+)? ?(?:ky|ki|kg|can)\b'
    r'|cao (?:khoang |hon |gan )?(?:\d ?m ?\d{0,2}|\d{3} ?cm)\b)',
  );
  static const _weather = {
    'mưa', 'nắng', 'bão', 'rét', 'lạnh', 'nóng', 'gió', 'sấm', 'giông', //
  };
  static const _weatherExtra = {
    'trời', 'có', 'sẽ', 'to', 'lớn', 'nhỏ', 'phùn', 'rào', 'quá', 'lắm', //
    'gắt', 'rồi', 'hơi', 'rất',
  };

  /// "Mình nặng 70 ký", "mai mưa" kể một điều, không phải việc cần làm.
  static String? _notATask(String question, DateTime now) {
    if (_bodyFact.hasMatch(foldVietnamese(question))) {
      return 'Cân nặng và chiều cao bạn cập nhật ở màn "Lộ trình vận động" nhé, '
          'mình chưa sửa được từ đây.';
    }
    // So đúng dấu, vì "mua" gõ không dấu là mua chứ không phải mưa.
    final title = VietnameseWords(
      VoiceTaskParser.parse(question, now: now).title,
    ).words;
    if (title.any(_weather.contains) &&
        title.every((w) => _weather.contains(w) || _weatherExtra.contains(w))) {
      return 'Câu này nói về thời tiết nên mình không thêm việc. Nếu cần mang '
          'theo gì, bạn thử "nhắc mang ô mai 7h".';
    }
    return null;
  }

  static const _feelings = {
    'mệt', 'met', 'buồn', 'vui', 'chán', 'đói', 'khát', 'đau', 'ốm', 'sốt', //
    'nản', 'lười', 'stress', 'oải', 'khỏe', 'sướng', 'tức', 'bực', 'no',
  };
  static const _feelingExtra = {
    'quá', 'qua', 'lắm', 'ghê', 'ghe', 'hơi', 'rất', 'rã', 'rời', 'mỏi', //
    'đầu', 'bụng', 'lưng', 'họng', 'mình', 'tôi', 'em', 'người', 'thấy',
    'đang', 'bị', 'cả', 'thật', 'vãi', 'ngủ', 'muốn', 'xỉu', 'nay', 'ngày',
  };
  static final _age = RegExp(r'(?:^| )\d{1,3} tuoi$');
  static final _pastTime = RegExp(
    r'(?:^| )(?:toi qua|dem qua|hom qua|hom kia|hoi nay|vua nay|luc nay|'
    r'(?:tuan|thang) truoc|nam ngoai|nam truoc)(?= |$)',
  );
  static final _futureTime = RegExp(
    r'(?:^| )(?:mai|mot|ngay kia|(?:tuan|thang|nam) (?:sau|toi)|sap toi|nua|'
    r'(?:sang|trua|chieu|toi|hom) nay)(?= |$)',
  );

  /// "Hôm nay mệt quá", "mình 25 tuổi", "tối qua ngủ 5 tiếng": kể chuyện chứ
  /// không nhờ nhắc. Chỉ dùng để chặn việc đề nghị thêm.
  static bool _isStory(String question, String title) {
    final folded = foldVietnamese(question);
    if (_age.hasMatch(folded) ||
        (_pastTime.hasMatch(folded) && !_futureTime.hasMatch(folded))) {
      return true;
    }
    final words = VietnameseWords(title).words;
    return words.any(_feelings.contains) &&
        words.every((w) => _feelings.contains(w) || _feelingExtra.contains(w));
  }

  static const _storyReply = ScheduleReply(
    text:
        'Mình hiểu đây là câu kể nên không thêm việc. Cần nhắc gì, bạn thử '
        '"nhắc uống nước 15h".',
  );

  /// Chỉ có mô hình nghĩ là câu kể, nên để người dùng quyết định.
  static const _maybeStoryReply = ScheduleReply(
    text:
        'Mình nghĩ đây là câu kể nên chưa thêm việc. Nếu bạn muốn thêm thì bấm '
        'nút dưới.',
    choices: ['add_task'],
  );

  static final _donePart = RegExp(
    r'^(.+?)\s(?:xong rồi|xong|xong roi)(?:\s+(?:thì|thi))?\s+'
    r'(?=(?:mai|mốt|sáng|sang|trưa|trua|chiều|chieu|tối|toi|hôm|hom|ngày|ngay|'
    r'thứ|thu|tuần|tuan|chủ nhật|chu nhat|\d+\s*(?:h|giờ|gio))(?![\p{L}]))',
    caseSensitive: false,
    unicode: true,
  );

  /// "Họp nhóm xong rồi mai đi bơi": phần đầu đã xong, chỉ còn việc đi bơi. Phần
  /// đầu có giờ riêng thì là lịch cần thêm, nên giữ cả câu.
  static String _afterDonePart(String question, DateTime now) {
    final done = _donePart.firstMatch(question);
    if (done == null ||
        VoiceTaskParser.parse(done.group(1)!, now: now).dueDate != null) {
      return question;
    }
    final rest = question.substring(done.end);
    final parsed = VoiceTaskParser.parse(rest, now: now);
    return parsed.dueDate == null || parsed.title.trim().isEmpty
        ? question
        : rest;
  }

  static const _plans = [
    'định mua', 'định đi', 'định ăn', 'định chi', 'định sắm', 'định đổi', //
    'định đặt', 'định thuê', 'định cho', 'định tặng', 'định nâng', 'dự định',
    'đang định', 'tính mua', 'tính đi', 'tính đổi', 'tính sắm', 'tính thuê',
    'muốn mua', 'muốn đổi', 'muốn sắm', 'muốn thuê', 'sắp mua', 'nếu mua',
    'có nên',
  ];

  /// "Bình định", "gia định", "máy tính mua ..." không phải dự định.
  static const _notPlans = [
    'chỉ định', 'gia định', 'bình định', 'cố định', 'khám định', 'nam định', //
    'máy tính',
  ];
  static const _afterPriceWord = {
    'vi', 'han', 'dinh', 'su', 'do', 'sach', 'treo', 'de', 'ke', 've', //
    'phoi', 'cong', 'cay', 'cam',
  };

  /// "Định mua áo 300k", "giá phở giờ 60k", "lương 20tr có đủ sống không": tiền
  /// chưa hề ra vào.
  static bool _isPlanOrPriceQuestion(String question) {
    final sentence = VietnameseWords(question);
    final words = sentence.words;
    if (sentence.containsAny(_plans) && !sentence.containsAny(_notPlans)) {
      return true;
    }
    if (words.length > 1 &&
        sentence.indexOf('giá') == 0 &&
        !_afterPriceWord.contains(foldVietnamese(words[1]))) {
      return true;
    }
    final last = VietnameseWords(words.last);
    return last.contains('chưa') ||
        (last.containsAny(const ['không', 'ko', 'hông']) &&
            sentence.containsAny(const [
              'có',
              'được',
              'đủ',
              'nên',
              'đắt',
              'mắc',
              'rẻ',
            ]));
  }

  static const _offTopic =
      'Mình chỉ giúp được về công việc, chi tiêu và sức khỏe của bạn.\n'
      '$helpText';

  /// Làm theo ý định người dùng đã chỉ. Thiếu chi tiết thì nói rõ thiếu gì.
  static ScheduleReply _asTold(
    String intent,
    String question,
    List<TaskModel> tasks,
    DateTime now,
    Iterable<ExpenseModel>? history,
  ) {
    switch (intent) {
      case 'expense' || 'income':
        return _money(
              question,
              now,
              history,
              looksIncome: intent == 'income',
              told: true,
            ) ??
            const ScheduleReply(
              text:
                  'Câu này chưa có số tiền nên mình chưa ghi được. Thử '
                  '"cà phê 35k".',
            );
      case 'move_task' || 'cancel_task':
        return _change(
              question,
              tasks,
              now,
              isMove: intent == 'move_task',
              told: true,
            ) ??
            const ScheduleReply(
              text:
                  'Mình chưa thấy tên việc nào trong câu này. Bạn gõ đủ tên '
                  'việc đang có trong danh sách nhé.',
            );
      case 'add_task':
        final parsed = VoiceTaskParser.parse(question, now: now);
        return parsed.title.trim().isEmpty
            ? const ScheduleReply(text: 'Bạn muốn thêm việc gì?')
            : _addReply(parsed);
      default:
        return const ScheduleReply(text: _offTopic);
    }
  }

  /// Tìm không thấy. "Tìm phòng trọ" cũng có thể là một việc cần làm, nên vẫn đề
  /// nghị thêm; câu hỏi ("tìm ... ở đâu?") thì không.
  static ScheduleReply _notFound(String question, String query, DateTime now) {
    final text = 'Mình không thấy việc nào có "$query".';
    final parsed = VoiceTaskParser.parse(question, now: now);
    if (question.contains('?') || parsed.title.trim().isEmpty) {
      return ScheduleReply(text: text);
    }
    final add = _addReply(parsed);
    return ScheduleReply(text: '$text\n${add.text}', action: add.action);
  }

  static ScheduleReply _addReply(ParsedVoiceTask parsed) {
    final title = parsed.title.trim();
    final due = parsed.dueDate;
    final recurrence = parsed.recurrence ?? TaskRecurrence.none;
    return ScheduleReply(
      text: _withWarning(
        due == null
            ? 'Thêm "$title" vào danh sách việc? Việc này chưa có ngày giờ.'
            : _addQuestion(
                title,
                due,
                parsed.endAt,
                parsed.dueDates,
                recurrence,
              ),
        parsed.warning,
      ),
      action: ScheduleAction(
        kind: ScheduleActionKind.add,
        title: title,
        dueDate: due,
        endAt: due == null ? null : parsed.endAt,
        dueDates: due == null ? const [] : parsed.dueDates,
        recurrence: due == null ? TaskRecurrence.none : recurrence,
        categoryId: TaskCategorizer.suggest(title),
      ),
    );
  }

  /// "Sáng nay cà phê 35k". `null` khi không có số tiền, hoặc khi câu nói về
  /// ngày sắp tới: "mai đóng tiền điện 500k" là việc cần làm, chưa phải đã chi.
  static ScheduleReply? _money(
    String question,
    DateTime now,
    Iterable<ExpenseModel>? history, {
    required bool looksIncome,
    bool told = false,
    bool known = false,
  }) {
    final parsed = ExpenseTextParser.parse(
      question,
      now: now,
      isIncome: told ? looksIncome : null,
    );
    final amount = parsed.amount;
    if (amount == null ||
        amount <= 0 ||
        !ExpenseTextParser.mentionsMoney(question) ||
        foldVietnamese(question).contains('ngan sach')) {
      return null;
    }
    if (!told && _isUpcoming(question, now)) {
      return null;
    }
    if (!told && _isPlanOrPriceQuestion(question)) {
      return const ScheduleReply(
        text:
            'Câu này giống dự định hoặc câu hỏi nên mình chưa ghi. Khi tiền đã '
            'ra vào thật, bạn nhắn lại nhé, ví dụ "mua áo 300k".',
      );
    }
    if (parsed.isTransfer && !told) {
      return const ScheduleReply(
        text: 'Rút tiền chỉ là chuyển sang tiền mặt nên mình không ghi.',
      );
    }
    if (known &&
        CategoryLearner.predict(
              parsed.note,
              isIncome: parsed.isIncome,
              history: history ?? ExpenseDb.getAll(),
            ) ==
            null) {
      return null;
    }
    // Luật và mạng nơ-ron nghĩ khác nhau thì để người dùng chọn. Khoản ở nơi đã
    // từng ghi thì mạng không có ý kiến, nên theo luật.
    if (!told && !known && looksIncome != parsed.isIncome) {
      return ScheduleReply(
        text: '${formatMoney(amount)} này là tiền vào hay tiền ra?',
        choices: const ['income', 'expense'],
      );
    }
    final categoryId =
        CategoryLearner.guess(
          parsed.note,
          isIncome: parsed.isIncome,
          history: history ?? ExpenseDb.getAll(),
        ) ??
        defaultCategoryId(isIncome: parsed.isIncome);
    return moneyReply(
      ParsedExpense(
        note: parsed.note,
        amount: amount,
        isIncome: parsed.isIncome,
        categoryId: categoryId,
        date: parsed.date ?? now,
      ),
      now: now,
    );
  }

  /// Câu nói về ngày mai trở đi.
  static bool _isUpcoming(String question, DateTime now) =>
      VoiceTaskParser.parse(
        question,
        now: now,
      ).dueDate?.isAfter(DateTime(now.year, now.month, now.day, 23, 59)) ??
      false;

  /// Đề nghị ghi một khoản đã đủ chi tiết, cũng dùng khi người dùng đổi nhóm.
  static ScheduleReply moneyReply(ParsedExpense money, {DateTime? now}) {
    final date = money.date;
    final today = now ?? DateTime.now();
    final isToday =
        date == null ||
        (date.year == today.year &&
            date.month == today.month &&
            date.day == today.day);
    return ScheduleReply(
      text:
          'Ghi ${money.isIncome ? 'thu' : 'chi'} ${formatMoney(money.amount!)}, '
          'nhóm ${expenseCategoryFor(money.categoryId!).label}'
          '${isToday ? '' : ', ngày ${_shortDate(date)}'}?',
      action: ScheduleAction(
        kind: ScheduleActionKind.money,
        title: money.note,
        money: money,
      ),
    );
  }

  /// Các việc chưa xong có tên nằm trong câu.
  static List<TaskModel> _namedIn(String question, List<TaskModel> tasks) {
    final words = VietnameseWords(question);
    return tasks
        .where(
          (t) =>
              !t.isCompleted &&
              t.title.trim().isNotEmpty &&
              words.contains(VietnameseWords(t.title).words.join(' ')),
        )
        .toList();
  }

  /// "Hoãn họp nhóm tới thứ sáu", "không đi bơi nữa": tìm đúng một việc có tên
  /// nằm trong câu. `null` khi không có hoặc có nhiều, để luật sau xử lý.
  static ScheduleReply? _change(
    String question,
    List<TaskModel> tasks,
    DateTime now, {
    required bool isMove,
    bool told = false,
  }) {
    final matches = _namedIn(question, tasks);
    if (matches.length != 1) {
      return null;
    }
    final task = matches.single;
    // Có sẵn từ "hủy", "dời" không bị phủ định thì ý đã rõ, khỏi hỏi lại.
    if (!told &&
        !VietnameseWords(question).containsAny(_changeVerbs) &&
        SentenceModel.isTelling(question)) {
      return ScheduleReply(
        text: 'Bạn muốn làm gì với "${task.title}"?',
        choices: const ['move_task', 'cancel_task'],
      );
    }
    if (!isMove) {
      return ScheduleReply(
        text: 'Hủy "${task.title}"?',
        action: ScheduleAction(
          kind: ScheduleActionKind.cancel,
          title: task.title,
          taskId: task.id,
        ),
      );
    }
    final parsed = VoiceTaskParser.parse(question, now: now);
    final due = QuickScheduleCommandParser.movedDue(
      task,
      parsed.dueDate,
      now: now,
    );
    if (due == null) {
      return ScheduleReply(text: 'Bạn muốn dời "${task.title}" sang lúc nào?');
    }
    return ScheduleReply(
      text: _withWarning(
        'Dời "${task.title}" sang ${_formatSpan(due, parsed.endAt)}?',
        parsed.warning,
      ),
      action: ScheduleAction(
        kind: ScheduleActionKind.move,
        title: task.title,
        dueDate: due,
        endAt: parsed.endAt,
        taskId: task.id,
      ),
    );
  }

  /// "Thêm X lúc ...?", hoặc liệt kê từng ngày khi tạo nhiều việc.
  static String _addQuestion(
    String title,
    DateTime due,
    DateTime? endAt,
    List<DateTime> dueDates,
    TaskRecurrence recurrence,
  ) {
    final repeat = recurrence == TaskRecurrence.none
        ? ''
        : ', lặp ${recurrence.label.toLowerCase()}';
    if (dueDates.length < 2) {
      return 'Thêm "$title" lúc ${_formatSpan(due, endAt)}$repeat?';
    }
    final time = endAt == null ? _hhmm(due) : '${_hhmm(due)}-${_hhmm(endAt)}';
    return 'Thêm ${dueDates.length} việc "$title" lúc $time$repeat?\n'
        '${dueDates.map((day) => '• ${_dayLabel(day)}').join('\n')}';
  }

  static ScheduleReply _fromCommand(QuickScheduleCommand command) {
    switch (command.action) {
      case QuickScheduleAction.add:
        final due = command.dueDate;
        return ScheduleReply(
          text: _withWarning(
            due == null
                ? 'Thêm "${command.title}"?'
                : _addQuestion(
                    command.title!,
                    due,
                    command.endAt,
                    command.dueDates,
                    command.recurrence,
                  ),
            command.warning,
          ),
          action: ScheduleAction(
            kind: ScheduleActionKind.add,
            title: command.title!,
            dueDate: due,
            endAt: command.endAt,
            dueDates: command.dueDates,
            recurrence: command.recurrence,
            categoryId: TaskCategorizer.suggest(command.title!),
          ),
        );
      case QuickScheduleAction.move:
      case QuickScheduleAction.cancel:
        if (command.candidates.isEmpty) {
          return const ScheduleReply(
            text: 'Không tìm thấy công việc nào khớp tên đó.',
          );
        }
        if (command.candidates.length > 1) {
          final names = command.candidates
              .map((t) => '• ${t.title}')
              .join('\n');
          return ScheduleReply(
            text: 'Có nhiều việc khớp, bạn nói rõ hơn nhé:\n$names',
          );
        }
        final task = command.candidates.single;
        if (command.action == QuickScheduleAction.cancel) {
          return ScheduleReply(
            text: 'Hủy "${task.title}"?',
            action: ScheduleAction(
              kind: ScheduleActionKind.cancel,
              title: task.title,
              taskId: task.id,
            ),
          );
        }
        final due = command.dueDate;
        return ScheduleReply(
          text: due == null
              ? 'Chưa nhận ra thời gian mới.'
              : _withWarning(
                  'Dời "${task.title}" sang '
                  '${_formatSpan(due, command.endAt)}?',
                  command.warning,
                ),
          action: due == null
              ? null
              : ScheduleAction(
                  kind: ScheduleActionKind.move,
                  title: task.title,
                  dueDate: due,
                  endAt: command.endAt,
                  taskId: task.id,
                ),
        );
      case QuickScheduleAction.invalid:
        return ScheduleReply(text: command.error ?? helpText);
    }
  }

  /// Câu hỏi hoặc câu chỉ nói khoảng thời gian ("lịch tuần sau") là xin tóm tắt.
  /// Có nội dung khác ("họp khách tuần sau") thì là đặt lịch.
  static bool _asksForSummary(String folded) =>
      _looksLikeQuestion(folded) ||
      folded.replaceAll(_summaryWords, ' ').trim().isEmpty;

  static final _summaryWords = RegExp(
    r'(?<=^|\s)(?:tuan|nay|toi|sau|ngay|nua|tiep|theo|\d+|hai|ba|bon|nam|bay|tam|'
    r'chin|muoi|may|lich|viec|cong|tom|tat|xem|cho|cua|minh|trong|cac|co|'
    r'nhung|ke|hoach|liet|di|het|biet)(?=\s|$)|[^a-z0-9\s]',
  );

  static String _withWarning(String text, String? warning) =>
      warning == null ? text : '$text\n${_sentence(warning)}';

  static String _sentence(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  static String _formatSpan(DateTime start, DateTime? end) =>
      end == null ? _formatDate(start) : '${_formatDate(start)}-${_hhmm(end)}';

  /// Khoảng thời gian cần tóm tắt, `null` nếu câu không hỏi về tuần hoặc số ngày.
  static (DateTime, DateTime)? _summaryRange(String folded, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (folded.contains(' tuan nay ') || folded.contains(' tuan nay?')) {
      return weekRange(now);
    }
    if (folded.contains(' tuan toi ') || folded.contains(' tuan sau ')) {
      return weekRange(now, weeksAhead: 1);
    }
    if (folded.contains(' tuan ') && folded.contains(' co gi ')) {
      return weekRange(now);
    }

    // "3 ngày tới", "hai ngày nữa", "mấy ngày tới" (mặc định 3 ngày).
    final match = RegExp(
      r' (\d{1,2}|hai|ba|bon|nam|sau|bay|tam|chin|muoi|may) ngay (toi|nua|tiep)',
    ).firstMatch(folded);
    if (match == null) {
      return null;
    }
    final word = match.group(1)!;
    final days = word == 'may' ? 3 : _numberWord(word);
    if (days == null || days <= 0) {
      return null;
    }
    return (today, today.add(Duration(days: days)));
  }

  /// Tuần bắt đầu từ thứ Hai. [weeksAhead] = 1 là tuần tới.
  static (DateTime, DateTime) weekRange(DateTime now, {int weeksAhead = 0}) {
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final start = monday.add(Duration(days: 7 * weeksAhead));
    return (start, start.add(const Duration(days: 7)));
  }

  /// Danh sách việc chưa xong có hạn trong [from, to), nhóm theo ngày.
  static String rangeSummary(
    List<TaskModel> tasks,
    DateTime from,
    DateTime to, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final inRange = tasks.where((task) {
      final due = task.dueDate;
      return !task.isCompleted &&
          due != null &&
          !due.isBefore(from) &&
          due.isBefore(to);
    }).toList()..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

    final period =
        'từ ${_shortDate(from)} đến ${_shortDate(to.subtract(const Duration(days: 1)))}';
    final buffer = StringBuffer();

    if (inRange.isEmpty) {
      buffer.write('Không có việc nào $period.');
    } else {
      buffer.write('${inRange.length} việc $period:');
      DateTime? lastDay;
      for (final task in inRange) {
        final due = task.dueDate!;
        final day = DateTime(due.year, due.month, due.day);
        if (lastDay != day) {
          buffer.write('\n${_dayLabel(day)}');
          lastDay = day;
        }
        buffer.write('\n  ${_hhmm(due)}  ${task.title}');
      }
    }

    final overdue = tasks
        .where(
          (t) =>
              !t.isCompleted &&
              t.dueDate != null &&
              t.dueDate!.isBefore(current),
        )
        .length;
    if (overdue > 0 && from.isBefore(current)) {
      buffer.write('\n\nCòn $overdue việc đã quá hạn.');
    }
    return buffer.toString();
  }

  static bool _looksLikeQuestion(String folded) {
    return folded.contains('?') ||
        folded.contains(' gi ') ||
        folded.contains(' nao ') ||
        folded.contains(' bao nhieu ') ||
        folded.contains(' khi nao ');
  }

  static int? _numberWord(String word) {
    const map = {
      'hai': 2,
      'ba': 3,
      'bon': 4,
      'nam': 5,
      'sau': 6,
      'bay': 7,
      'tam': 8,
      'chin': 9,
      'muoi': 10,
    };
    return int.tryParse(word) ?? map[word];
  }

  static String _dayLabel(DateTime day) =>
      '${_weekdays[day.weekday - 1]} ${_shortDate(day)}';

  static String _shortDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';

  static String _hhmm(DateTime date) =>
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  static String _formatDate(DateTime date) =>
      '${_dayLabel(date)} ${_hhmm(date)}';
}
