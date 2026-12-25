import 'task_options.dart';
import 'urgency_words.dart';

class ParsedVoiceTask {
  const ParsedVoiceTask({
    required this.title,
    this.dueDate,
    this.priority,
    this.priorityInferred = false,
    this.useAlarm,
    this.recurrence,
    this.endAt,
    this.warning,
  });

  /// Nội dung công việc sau khi đã bỏ các cụm chỉ thời gian, mức ưu tiên...
  final String title;
  final DateTime? dueDate;
  final TaskPriority? priority;

  /// `true` khi mức ưu tiên được suy ra từ hạn chót gần chứ không nói rõ.
  final bool priorityInferred;

  /// `true`: đổ chuông báo thức, `false`: chỉ nhắc nhở, `null`: không nói rõ.
  final bool? useAlarm;
  final TaskRecurrence? recurrence;

  /// Giờ kết thúc khi câu nói rõ khoảng giờ: "từ 9 giờ đến 11 giờ".
  final DateTime? endAt;

  /// Phần thời gian không hiểu được hoặc không đặt được, để báo người dùng
  /// thay vì âm thầm bỏ qua.
  final String? warning;

  bool get hasSuggestions =>
      dueDate != null ||
      warning != null ||
      priority != null ||
      useAlarm != null ||
      recurrence != null;
}

/// Phân tích câu tiếng Việt (gõ hoặc nói) để tìm hạn chót, mức ưu tiên, kiểu
/// nhắc và kiểu lặp lại. Ví dụ: "báo cáo trong 3 tiếng nữa" -> hạn chót sau
/// 3 tiếng, ưu tiên cao.
class VoiceTaskParser {
  VoiceTaskParser._();

  /// Hạn chót gần hơn mức này mà không nói rõ mức ưu tiên thì coi là việc gấp.
  static const urgentWindow = Duration(hours: 6);

  // Dart không coi chữ có dấu là "word character" cho \b, nên tự định nghĩa
  // ranh giới từ bằng lookaround theo Unicode.
  static const _start = r'(?<![\p{L}\p{N}])';
  static const _end = r'(?![\p{L}\p{N}])';

  static RegExp _re(String pattern) =>
      RegExp('$_start(?:$pattern)$_end', caseSensitive: false, unicode: true);

  static const _durationNumber =
      r'\d{1,3}|mười lăm|muoi lam|hai mươi|hai muoi|ba mươi|ba muoi|'
      r'bốn lăm|nửa|nua|một|mot|hai|ba|bốn|bon|năm|sáu|bảy|tám|chín|mười|muoi';
  static const _clockNumber =
      r'\d{1,2}|mười một|muoi mot|mười hai|muoi hai|một|mot|hai|ba|bốn|bon|'
      r'năm|nam|sáu|sau|bảy|bay|tám|tam|chín|chin|mười|muoi';

  /// "lịch nhắc ..." là cách nói của "nhắc ...": đổi về "nhắc" để nhận diện
  /// đúng là thông báo và không để lại chữ "lịch" trong tên việc.
  static final _calendarReminderPrefix = RegExp(
    r'^\s*(?:lịch nhắc|lich nhac)\s+',
    caseSensitive: false,
    unicode: true,
  );

  /// [rollPastDateToNextYear]: "ngày 5 tháng 1" không ghi năm mà đã qua thì
  /// hiểu là năm sau. Nhập bằng giọng nói hoặc gõ thì nên bật; khi quét bảng
  /// hạn chót thì tắt, vì hạn đã qua phải bị bỏ đi.
  static ParsedVoiceTask parse(
    String input, {
    DateTime? now,
    bool rollPastDateToNextYear = true,
  }) {
    final currentTime = now ?? DateTime.now();
    final text = _Text(input.replaceFirst(_calendarReminderPrefix, 'nhắc '));

    // --- Lặp lại -----------------------------------------------------------
    TaskRecurrence? recurrence;
    if (text.take(_re(r'hàng ngày|hằng ngày|mỗi ngày|hang ngay|moi ngay')) !=
        null) {
      recurrence = TaskRecurrence.daily;
    } else if (text.take(
          _re(r'hàng tuần|hằng tuần|mỗi tuần|hang tuan|moi tuan'),
        ) !=
        null) {
      recurrence = TaskRecurrence.weekly;
    } else if (text.take(
          _re(r'hàng tháng|hằng tháng|mỗi tháng|hang thang|moi thang'),
        ) !=
        null) {
      recurrence = TaskRecurrence.monthly;
    }

    // --- Kiểu nhắc ----------------------------------------------------------
    bool? useAlarm;
    if (text.take(
          _re(
            r'(?:đặt |dat )?(?:báo thức|bao thuc)|đánh thức|danh thuc|'
            r'gọi dậy|goi day|đổ chuông|do chuong|reo chuông|reo chuong',
          ),
        ) !=
        null) {
      useAlarm = true;
    } else if (text.take(
          _re(
            r'(?:nhắc|nhac)(?: nhở| nho)?(?: (?:tôi|toi|mình|minh|em|anh|chị|chi))?',
          ),
        ) !=
        null) {
      useAlarm = false;
    }

    // --- Mức ưu tiên --------------------------------------------------------
    TaskPriority? priority;
    String? warning;
    final saidLow =
        text.take(
          _re(
            r'(?:không|khong|chưa|chua)(?: cần| can| phải| phai)?'
            r'(?: làm| lam)? (?:gấp|gap|ngay|khẩn|khan|quan trọng|quan trong)'
            r'(?: lắm| lam| gì| gi)?|'
            r'khi nào rảnh|khi rảnh|lúc rảnh|khi ranh|luc ranh|'
            r'ưu tiên thấp|uu tien thap|thong thả|thong tha',
          ),
        ) !=
        null;
    final saidMedium =
        !saidLow &&
        text.take(
              _re(r'ưu tiên (?:vừa|trung bình)|uu tien (?:vua|trung binh)'),
            ) !=
            null;
    final highPattern = _re(
      r'(?:(?:rất|rat|cực kỳ|cuc ky|cực|vô cùng|vo cung|hết sức|siêu) )?'
      r'(?:khẩn cấp|khan cap|khẩn|gấp|gap|hỏa tốc|hoa toc|quan trọng|'
      r'quan trong|ưu tiên cao|uu tien cao|ngay lập tức|ngay lap tuc|'
      r'cần làm ngay|can lam ngay|urgent)(?: lắm| quá)?',
    );
    bool isUrgent(RegExpMatch match) {
      final lower = text.value.toLowerCase();
      final gap = RegExp('gấp|gap').firstMatch(match.group(0)!.toLowerCase());
      return gap == null ||
          UrgencyWords.isUrgentGap(
            lower,
            match.start + gap.start,
            match.start + gap.end,
          );
    }

    // "Không quan trọng lắm nhưng gấp": phần khẩn nói rõ vẫn thắng.
    if (text.takeWhere(highPattern, isUrgent) != null) {
      priority = TaskPriority.high;
      // Bỏ các từ lặp lại như "gấp, quan trọng".
      while (text.takeWhere(highPattern, isUrgent) != null) {}
    } else if (saidLow) {
      priority = TaskPriority.low;
    } else if (saidMedium) {
      priority = TaskPriority.medium;
    }

    // --- Khoảng giờ: "từ 9 giờ đến 11 giờ", "14:00-15:30" ---------------
    // Phải xét trước "3 giờ tới" (sau 3 giờ nữa).
    final range = text.take(_timeRange);

    // --- Khoảng thời gian tương đối: "trong 3 tiếng nữa", "sau 30 phút" -----
    DateTime? exactDue;
    int? dayOffset;
    final durationPattern = RegExp(
      '$_start(?:(trong(?: vòng| vong)?|sau|còn|con)\\s+)?'
      '($_durationNumber)\\s*'
      '(phút|phut|p|tiếng|tieng|giờ|gio|h|ngày|ngay|tuần|tuan|tháng|thang)'
      '(?:\\s*(rưỡi|ruoi))?'
      '(?:\\s+(nữa|nua|tới|toi))?$_end',
      caseSensitive: false,
      unicode: true,
    );
    final duration = text.takeWhere(
      durationPattern,
      // Không có "trong/sau" hoặc "nữa/tới" thì "3 giờ" là giờ đồng hồ.
      (match) {
        if (match.group(1) == null && match.group(5) == null) {
          return false;
        }
        // "ngày 5 tháng tới" là một ngày cụ thể, không phải sau 5 tháng.
        final isMonth = _fold(match.group(3)!) == 'thang';
        return !isMonth || !_dayWordBefore.hasMatch(text.before(match));
      },
    );
    if (duration != null) {
      final amount = _durationValue(duration.group(2)!);
      final unit = duration.group(3)!.toLowerCase();
      final half = duration.group(4) != null ? 0.5 : 0.0;
      if (unit.startsWith('th')) {
        final target = _addMonths(currentTime, amount.round());
        dayOffset = DateTime.utc(target.year, target.month, target.day)
            .difference(
              DateTime.utc(
                currentTime.year,
                currentTime.month,
                currentTime.day,
              ),
            )
            .inDays;
      } else if (unit.startsWith('ng')) {
        dayOffset = amount.round();
      } else if (unit.startsWith('tu')) {
        dayOffset = (amount * 7).round();
      } else {
        final minutes = unit.startsWith('p') ? amount : (amount + half) * 60;
        exactDue = currentTime.add(Duration(minutes: minutes.round()));
      }
    }

    // --- Buổi trong ngày ----------------------------------------------------
    String? period;
    // "toi", "sang", "dem" không dấu trùng với "tôi", "sang", "đem" nên chỉ
    // nhận khi đi kèm "nay/mai".
    final periodPattern = _re(
      r'(sáng|trưa|trua|chiều|chieu|tối|đêm|khuya)(?:\s+(nay|mai))?|'
      r'(sang|toi|dem)\s+(nay|mai)',
    );
    String? periodOf(RegExpMatch match) =>
        _fold(match.group(1) ?? match.group(3)!);
    String? dayWordOf(RegExpMatch match) => match.group(2) ?? match.group(4);

    // --- Ngày ---------------------------------------------------------------
    DateTime? date;
    final today = DateTime(
      currentTime.year,
      currentTime.month,
      currentTime.day,
    );
    DateTime addDays(int days) =>
        DateTime(today.year, today.month, today.day + days);

    if (dayOffset != null) {
      date = addDays(dayOffset);
    }

    // "cuối tuần", "cuối tháng": ngày cuối cùng của khoảng đó.
    final endOf = text.take(
      _re(
        r'(cuối|cuoi|đầu|dau)\s+(tuần|tuan|tháng|thang)'
        r'(?:\s+(này|nay|sau|tới|toi))?',
      ),
    );
    if (endOf != null) {
      final atEnd = _fold(endOf.group(1)!) == 'cuoi';
      final word = endOf.group(3);
      final isNext = word != null && _fold(word) != 'nay';
      if (_fold(endOf.group(2)!) == 'tuan') {
        // Đầu tuần (thứ Hai) của tuần này luôn đã tới, nên hiểu là tuần sau.
        final weeks = isNext || !atEnd ? 1 : 0;
        date = addDays((atEnd ? 7 : 1) - today.weekday + 7 * weeks);
      } else {
        final months = isNext || !atEnd ? 1 : 0;
        date = atEnd
            ? DateTime(today.year, today.month + months + 1, 0)
            : DateTime(today.year, today.month + months);
      }
    }

    // Tuần được nhắc tới, để ghép với thứ: "thứ 6 tuần sau".
    int? weekOffset;
    final relativeDay = text.takeWhere(
      _re(
        r'hôm nay|hom nay|ngày mai|ngay mai|mai|ngày kia|ngay kia|ngày mốt|'
        r'ngay mot|tuần sau nữa|tuan sau nua|tuần sau|tuần tới|tuan sau|'
        r'tuan toi',
      ),
      // "Gặp chị Mai", "hoa mai" không phải ngày mai.
      (m) => !_isNotTomorrow(m, text.value),
    );
    if (relativeDay != null) {
      final phrase = _fold(relativeDay.group(0)!);
      if (phrase.contains('tuan')) {
        weekOffset = phrase.endsWith('nua') ? 2 : 1;
      }
      date = addDays(switch (phrase) {
        final p when p.contains('mai') => 1,
        final p when p.contains('kia') || p.contains('mot') => 2,
        final p when p.contains('tuan') => 7 * weekOffset!,
        _ => 0,
      });
    }

    // "tối nay", "sáng mai"...
    // "ăn tối" là tên bữa, giữ trong tên việc. Nó chỉ giúp hiểu giờ khi câu
    // có nói giờ hoặc ngày ("ăn tối lúc 7 giờ").
    String? mealPeriod;
    final mealMatch = text.firstWhere(
      periodPattern,
      (match) => _mealBefore.hasMatch(text.before(match)),
    );
    if (mealMatch != null) {
      mealPeriod = periodOf(mealMatch);
      final dayWord = dayWordOf(mealMatch);
      if (dayWord != null) {
        date = addDays(_fold(dayWord) == 'mai' ? 1 : 0);
        text.remove(mealMatch.end - dayWord.length, mealMatch.end);
      }
    }
    bool isPeriod(RegExpMatch match) =>
        !_mealBefore.hasMatch(text.before(match)) &&
        !_notPeriodAfter.hasMatch(text.after(match));

    final periodMatch = text.takeWhere(periodPattern, isPeriod);
    if (periodMatch != null) {
      period = periodOf(periodMatch);
      final dayWord = dayWordOf(periodMatch);
      if (dayWord != null) {
        date = addDays(_fold(dayWord) == 'mai' ? 1 : 0);
      }
    }

    final weekdayPattern = _re(
      r'(?:thứ|thu)\s*(2|3|4|5|6|7|hai|ba|tư|tu|năm|nam|sáu|sau|bảy|bay)'
      r'(?:\s+(?:này|nay))?|chủ nhật|chu nhat',
    );
    final weekdays = <int>{};
    for (
      var match = text.take(weekdayPattern);
      match != null;
      match = text.take(weekdayPattern)
    ) {
      weekdays.add(_weekdayValue(match.group(1)));
    }
    // Hôm nay đúng thứ được nói: còn kịp giờ thì là hôm nay, xét khi đã có giờ.
    var maybeToday = false;
    if (weekdays.isNotEmpty) {
      if (weekOffset != null) {
        final first = weekdays.reduce((a, b) => a < b ? a : b);
        date = addDays(first - today.weekday + 7 * weekOffset);
      } else {
        maybeToday = weekdays.contains(today.weekday);
        final nearest = weekdays
            .map((day) => (day - today.weekday) % 7)
            .map((diff) => diff == 0 ? 7 : diff)
            .reduce((a, b) => a < b ? a : b);
        date = addDays(nearest);
      }
      if (weekdays.length > 1) {
        warning =
            'Chưa đặt được nhiều thứ trong một việc, chỉ lấy ngày gần nhất. '
            'Hãy thêm từng việc cho các ngày còn lại.';
      }
    }

    // Dạng "ngày 15", "ngày 15 tháng 9", "15/9[/2026]", "15-9", "ngày 5 tháng sau".
    final dayMonth = text.takeWhere(
      _re(
        r'(?:ngày|ngay)\s+(?<d1>\d{1,2})'
        r'(?:\s*[/-]\s*(?<m1>\d{1,2})(?:[/-](?<y1>\d{4}|\d{2}))?'
        r'|\s+(?:tháng|thang)\s+(?:(?<m2>\d{1,2})|(?<next>sau|tới|toi|này|nay))'
        r'(?:\s+(?:năm|nam)\s+(?<y2>\d{4}))?)?'
        r'|(?<d3>\d{1,2})(?<sep>[/-])(?<m3>\d{1,2})(?:[/-](?<y3>\d{4}|\d{2}))?',
      ),
      (match) =>
          match.namedGroup('sep') != '-' ||
          match.namedGroup('y3') != null ||
          _isDashDate(match, text),
    );
    var invalidDate = false;
    if (dayMonth != null) {
      String? group(String name) => dayMonth.namedGroup(name);
      final day = int.parse(group('d1') ?? group('d3')!);
      final monthText = group('m1') ?? group('m2') ?? group('m3');
      final yearText = group('y1') ?? group('y2') ?? group('y3');
      final year = yearText == null
          ? null
          : int.parse(yearText) + (yearText.length == 2 ? 2000 : 0);
      final next = group('next');
      final resolved = monthText != null
          ? _resolveDate(
              day,
              int.parse(monthText),
              year,
              today,
              rollPastDateToNextYear,
            )
          : next != null
          ? _validDate(
              today.year,
              today.month + (_fold(next) == 'nay' ? 0 : 1),
              day,
            )
          : _resolveDayOfMonth(day, today, rollPastDateToNextYear);
      if (resolved == null) {
        // Ngày không tồn tại (như 31/2): không tự đoán ngày khác.
        invalidDate = true;
        warning =
            '"${dayMonth.group(0)!.trim()}" không có trong lịch, '
            'hãy chọn lại ngày.';
      }
      date = resolved;
      maybeToday = false;
    }

    // --- Giờ đồng hồ: "lúc 8 giờ 30", "3 giờ chiều", "14:30" ------------
    int? hour;
    int? minute;
    final clock = range != null
        ? null
        : text.takeWhere(
            RegExp(
              '$_start(?:(?:lúc|luc|vào|vao|khoảng|khoang)\\s+)?'
              '(?:($_clockNumber)\\s*(?:giờ|gio|g|h)'
              '(?:\\s*(kém|kem))?'
              '(?:\\s*(rưỡi|ruoi|\\d{1,2}|$_clockNumber))?'
              '(?:\\s*(?:phút|phut|p))?'
              '|(\\d{1,2})([:.])(\\d{2}))$_end',
              caseSensitive: false,
              unicode: true,
            ),
            // "chương 3.15", "5.10 km" là số thập phân, không phải giờ.
            (match) => match.group(5) != '.' || _isDottedTime(match, text),
          );
    if (clock != null) {
      if (clock.group(4) != null) {
        hour = int.parse(clock.group(4)!);
        minute = int.parse(clock.group(6)!);
      } else {
        hour = _clockValue(clock.group(1)!);
        final minuteText = clock.group(3);
        minute = minuteText == null
            ? 0
            : _fold(minuteText) == 'ruoi'
            ? 30
            : _clockValue(minuteText);
        if (clock.group(2) != null) {
          // "3 giờ kém 15" = 2 giờ 45.
          hour -= 1;
          minute = 60 - minute;
        }
      }
      if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
        hour = null;
        minute = null;
      }
    }

    // Buổi đứng sau giờ: "3 giờ chiều".
    if (period == null) {
      final trailingPeriod = text.takeWhere(periodPattern, isPeriod);
      if (trailingPeriod != null) {
        period = periodOf(trailingPeriod);
      }
    }
    if (period == null && (hour != null || date != null)) {
      period = mealPeriod;
    }
    if (period != null) {
      if (hour != null) {
        hour = _applyPeriod(hour, period);
      } else {
        hour = _defaultHour(period);
        minute = 0;
      }
    }

    // Đổi khoảng giờ thành giờ bắt đầu và số phút kéo dài.
    int? rangeMinutes;
    if (range != null) {
      final times = _rangeTimes(range, period);
      if (times != null) {
        hour = times.$1 ~/ 60;
        minute = times.$1 % 60;
        rangeMinutes = times.$2 - times.$1;
      }
    }

    if (maybeToday && hour != null) {
      final atToday = DateTime(
        today.year,
        today.month,
        today.day,
        hour,
        minute ?? 0,
      );
      if (atToday.isAfter(currentTime)) {
        date = today;
      }
    }

    // --- Ghép hạn chót -----------------------------------------------------
    DateTime? dueDate = exactDue;
    if (dueDate == null && !invalidDate && (date != null || hour != null)) {
      final hasDate = date != null;
      final day = date ?? today;
      dueDate = DateTime(
        day.year,
        day.month,
        day.day,
        hour ?? 23,
        minute ?? 59,
      );
      if (!hasDate && dueDate.isBefore(currentTime)) {
        dueDate = DateTime(
          dueDate.year,
          dueDate.month,
          dueDate.day + 1,
          dueDate.hour,
          dueDate.minute,
        );
      }
    }

    // --- Suy ra mức ưu tiên từ hạn chót gần --------------------------------
    var priorityInferred = false;
    if (priority == null &&
        dueDate != null &&
        !dueDate.isAfter(currentTime.add(urgentWindow))) {
      priority = TaskPriority.high;
      priorityInferred = true;
    }

    return ParsedVoiceTask(
      title: _cleanTitle(text.value, input),
      dueDate: dueDate,
      priority: priority,
      priorityInferred: priorityInferred,
      useAlarm: useAlarm,
      recurrence: recurrence,
      endAt: dueDate == null || rangeMinutes == null
          ? null
          : dueDate.add(Duration(minutes: rangeMinutes)),
      warning: warning,
    );
  }

  static final _emptyLabel = RegExp(
    r'^(?:công |cong )?(?:việc|viec)\s*[:,-]\s*',
    caseSensitive: false,
    unicode: true,
  );

  static final _dayWordBefore = RegExp(
    '$_start(?:ngày|ngay)\\s+\$',
    caseSensitive: false,
    unicode: true,
  );

  /// Bữa ăn: "ăn tối", "cơm trưa", "bữa sáng".
  static final _mealBefore = RegExp(
    '$_start(?:ăn|an|cơm|com|bữa|bua|tiệc|tiec)\\s+\$',
    caseSensitive: false,
    unicode: true,
  );

  /// "tối thiểu", "sáng tạo", "chiều cao" không phải buổi trong ngày.
  static final _notPeriodAfter = RegExp(
    '^\\s+(?:thiểu|đa|ưu|giản|tăm|mật|kiến|tạo|tác|lập|suốt|chế|sủa|cao|dài|'
    'rộng|sâu|lòng|chuộng|hướng)$_end',
    caseSensitive: false,
    unicode: true,
  );

  static const _periodWord =
      'sáng|sang|trưa|trua|chiều|chieu|tối|toi|đêm|dem|khuya';
  static const _halfOrMinute = 'rưỡi|ruoi|\\d{1,2}';

  static final _timeRange = RegExp(
    '$_start(?:(?<from>từ|tu)\\s+|(?:lúc|luc)\\s+)?'
    '(?:(?<h1>$_clockNumber)\\s*(?:giờ|gio|g|h)(?:\\s*(?<m1>$_halfOrMinute))?'
    '|(?<h2>\\d{1,2}):(?<m2>\\d{2})|(?<bare>\\d{1,2}))'
    '(?:\\s*(?<p1>$_periodWord))?'
    '\\s*(?:đến|den|tới|toi|-|–|—)\\s*'
    '(?:(?<h3>$_clockNumber)\\s*(?:giờ|gio|g|h)(?:\\s*(?<m3>$_halfOrMinute))?'
    '|(?<h4>\\d{1,2}):(?<m4>\\d{2}))'
    '(?:\\s*(?<p2>$_periodWord))?$_end',
    caseSensitive: false,
    unicode: true,
  );

  /// Phút bắt đầu và kết thúc tính từ 0 giờ. [outer] là buổi nói ở chỗ khác
  /// trong câu. `null` khi giờ không hợp lệ.
  static (int, int)? _rangeTimes(RegExpMatch range, String? outer) {
    String? group(String name) => range.namedGroup(name);
    int minuteOf(String? value) => value == null
        ? 0
        : _fold(value) == 'ruoi'
        ? 30
        : int.parse(value);
    int hourOf(String value) => _clockValue(value);

    final startHour = hourOf(group('h1') ?? group('h2') ?? group('bare')!);
    final endHour = hourOf(group('h3') ?? group('h4')!);
    final startMinute = minuteOf(group('m1') ?? group('m2'));
    final endMinute = minuteOf(group('m3') ?? group('m4'));
    if (startHour > 23 || endHour > 23 || startMinute > 59 || endMinute > 59) {
      return null;
    }
    final startWord = group('p1');
    final endWord = group('p2');
    final startPeriod = startWord == null ? null : _fold(startWord);
    final endPeriod = endWord == null ? outer : _fold(endWord);

    final end =
        (endPeriod == null ? endHour : _applyPeriod(endHour, endPeriod)) * 60 +
        endMinute;
    var start =
        (startPeriod == null
                ? startHour
                : _applyPeriod(startHour, startPeriod)) *
            60 +
        startMinute;
    // "từ 2 giờ đến 4 giờ chiều": buổi nói ở cuối dùng cho cả hai đầu, trừ khi
    // làm giờ bắt đầu vượt quá giờ kết thúc ("từ 10 giờ đến 2 giờ chiều").
    if (startPeriod == null && endPeriod != null) {
      final shifted = _applyPeriod(startHour, endPeriod) * 60 + startMinute;
      if (shifted < end) {
        start = shifted;
      }
    }
    if (end > start) {
      return (start, end);
    }
    // "từ 8 giờ tối đến 10 giờ" hoặc qua đêm "từ 22 giờ đến 6 giờ".
    final sameHalf = end + 12 * 60;
    return (
      start,
      endHour < 12 && endPeriod == null && sameHalf > start
          ? sameHalf
          : end + 24 * 60,
    );
  }

  static final _countingBefore = RegExp(
    '$_start(?:trang|bài|bai|chương|chuong|câu|cau|mục|muc|phần|phan|tập|tap|'
    'lớp|lop|tỉ số|tỷ số|số|so|size|khoảng|khoang|từ|tu|phòng|phong|tầng|'
    'tang|bản|ban|phiên bản|version|v|điểm|diem|giá|gia|tuổi|tuoi|thắng|thua)'
    '\\s+\$',
    caseSensitive: false,
    unicode: true,
  );

  /// "15-1" là ngày khi đứng cuối câu hoặc ngay trước phần giờ; "5-6 km",
  /// "trang 10-12" là khoảng số.
  static bool _isDashDate(RegExpMatch match, _Text text) =>
      !_countingBefore.hasMatch(text.before(match)) &&
      RegExp(
        r'^\s*(?:$|[,.;!?]|(?:lúc|luc|vào|vao|sáng|trưa|chiều|tối|đêm)\s|'
        r'\d{1,2}\s*(?:h|g|giờ|gio|:))',
        caseSensitive: false,
        unicode: true,
      ).hasMatch(text.after(match));

  static final _clockCue = RegExp(
    r'^(?:lúc|luc|vào|vao)',
    caseSensitive: false,
    unicode: true,
  );

  static bool _isDottedTime(RegExpMatch match, _Text text) {
    if (_clockCue.hasMatch(match.group(0)!)) {
      return true;
    }
    return !_countingBefore.hasMatch(text.before(match)) &&
        RegExp(
          r'^\s*(?:$|[,;!?]|(?:sáng|trưa|chiều|tối|đêm|ngày|mai|hôm|thứ|tại|'
          r'ở|với)(?![\p{L}\p{N}]))',
          caseSensitive: false,
          unicode: true,
        ).hasMatch(text.after(match));
  }

  /// Ngày có nói tháng. Không nói năm mà đã qua thì sang năm sau; 29/2 thì tới
  /// năm nhuận gần nhất.
  static DateTime? _resolveDate(
    int day,
    int month,
    int? year,
    DateTime today,
    bool roll,
  ) {
    if (year != null) {
      return _validDate(year, month, day);
    }
    if (!roll) {
      return _validDate(today.year, month, day);
    }
    // Hai năm nhuận liên tiếp cách nhau tối đa 8 năm.
    for (var offset = 0; offset <= 8; offset++) {
      final candidate = _validDate(today.year + offset, month, day);
      if (candidate != null && !candidate.isBefore(today)) {
        return candidate;
      }
    }
    return null;
  }

  /// Chỉ nói "ngày 5": lần tới có ngày đó, bỏ qua tháng không đủ ngày.
  static DateTime? _resolveDayOfMonth(int day, DateTime today, bool roll) {
    if (!roll) {
      return _validDate(today.year, today.month, day);
    }
    for (var offset = 0; offset <= 2; offset++) {
      final month = DateTime(today.year, today.month + offset);
      final candidate = _validDate(month.year, month.month, day);
      if (candidate != null && !candidate.isBefore(today)) {
        return candidate;
      }
    }
    return null;
  }

  /// Cộng tháng, giữ trong tháng đích: 31/12 thêm 2 tháng là 28/2.
  static DateTime _addMonths(DateTime from, int months) {
    final lastDay = DateTime(from.year, from.month + months + 1, 0);
    return from.day >= lastDay.day
        ? lastDay
        : DateTime(from.year, from.month + months, from.day);
  }

  static final _addLead = RegExp(
    r'^(?:(?:tôi|toi|mình|minh|em|tớ|to)\s+)?'
    r'(?:(?:muốn|muon|cần|can|phải|phai)\s+)?'
    r'(?:thêm|them|tạo|tao|ghi|đặt|dat)'
    r'(?:\s+(?:lịch nhắc|lich nhac|lịch|lich|công việc|cong viec|việc|viec|'
    r'nhắc nhở|nhac nho|nhắc|nhac))*'
    r'(?:\s+|$)',
    caseSensitive: false,
    unicode: true,
  );

  static final _commandOnly = RegExp(
    r'^(?:(?:tôi|toi|mình|minh|em|tớ|to)\s*)?'
    r'(?:(?:muốn|muon|cần|can|phải|phai)\s*)?'
    r'(?:(?:lịch nhắc|lich nhac|lịch|lich|nhắc|nhac|công việc|cong viec|việc|viec)\s*)*$',
    caseSensitive: false,
    unicode: true,
  );

  static String _cleanTitle(String text, String fallback) {
    final connectors = RegExp(
      '^(?:\\s|[,.;:!?-]|(?:lúc|luc|vào|vao|trước|truoc|trong|sau|nữa|nua|'
      'và|va|để|de|cho|nhưng|nhung)$_end)+|'
      '(?:\\s|[,.;:!?-]|$_start(?:lúc|luc|vào|vao|trước|truoc|trong|sau|'
      'nữa|nua|và|va|để|de|cho|nhưng|nhung|nhé|nhe|nha))+\$',
      caseSensitive: false,
      unicode: true,
    );
    var cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    // "Việc rất quan trọng: nộp hồ sơ" còn lại "Việc : nộp hồ sơ".
    cleaned = cleaned.replaceFirst(_emptyLabel, '');
    cleaned = cleaned.replaceAll(connectors, '').trim();
    // Bỏ cụm chỉ lệnh ở đầu: "tôi muốn thêm công việc", "thêm việc"...
    cleaned = cleaned.replaceFirst(_addLead, '').trim();
    // Chỉ còn từ chỉ lệnh thì không có tên việc, để người dùng nhập lại.
    if (_commandOnly.hasMatch(cleaned)) {
      return '';
    }
    if (cleaned.isEmpty) {
      return fallback.trim();
    }
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  /// Bỏ dấu để so sánh đơn giản.
  static String _fold(String value) {
    const from =
        'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợ'
        'ùúủũụưừứửữựỳýỷỹỵđ';
    const to =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooo'
        'uuuuuuuuuuuyyyyyd';
    final buffer = StringBuffer();
    for (final char in value.toLowerCase().split('')) {
      final index = from.indexOf(char);
      buffer.write(index == -1 ? char : to[index]);
    }
    return buffer.toString();
  }

  static double _durationValue(String value) {
    final folded = _fold(value);
    return switch (folded) {
      'nua' => 0.5,
      'muoi lam' => 15,
      'hai muoi' => 20,
      'ba muoi' => 30,
      'bon lam' => 45,
      _ => _clockValue(value).toDouble(),
    };
  }

  static int _clockValue(String value) {
    return switch (_fold(value)) {
      'mot' => 1,
      'hai' => 2,
      'ba' => 3,
      'bon' => 4,
      'nam' => 5,
      'sau' => 6,
      'bay' => 7,
      'tam' => 8,
      'chin' => 9,
      'muoi' => 10,
      'muoi mot' => 11,
      'muoi hai' => 12,
      final other => int.tryParse(other) ?? 0,
    };
  }

  static int _weekdayValue(String? value) {
    if (value == null) {
      return DateTime.sunday;
    }
    return switch (_fold(value)) {
      '2' || 'hai' => DateTime.monday,
      '3' || 'ba' => DateTime.tuesday,
      '4' || 'tu' => DateTime.wednesday,
      '5' || 'nam' => DateTime.thursday,
      '6' || 'sau' => DateTime.friday,
      _ => DateTime.saturday,
    };
  }

  static int _applyPeriod(int hour, String period) {
    return switch (period) {
      'chieu' || 'toi' when hour < 12 => hour + 12,
      'trua' when hour <= 2 => hour + 12,
      // 12 giờ đêm là 0 giờ của ngày kế tiếp; DateTime tự sang ngày.
      'dem' || 'khuya' when hour == 12 => 24,
      'dem' || 'khuya' when hour >= 7 && hour < 12 => hour + 12,
      'sang' when hour == 12 => 0,
      _ => hour,
    };
  }

  static int _defaultHour(String period) {
    return switch (period) {
      'sang' => 8,
      'trua' => 12,
      'chieu' => 15,
      'toi' => 20,
      _ => 22,
    };
  }
}

/// Ngày có thật trong lịch (loại 31/2, 30/2), hoặc null nếu không tồn tại.
DateTime? _validDate(int year, int month, int day) {
  final date = DateTime(year, month, day);
  final expected = DateTime(year, month);
  return date.month == expected.month && date.day == day ? date : null;
}

/// Từ xưng hô đứng ngay trước "mai": "chị mai", "bé mai".
final _kinshipBeforeMai = RegExp(
  r'(?<![\p{L}\p{N}])(?:chị|chi|anh|bạn|ban|cô|co|chú|chu|bác|bac|dì|di|mẹ|me|'
  r'bố|bo|thầy|thay|cậu|cau|em|bé|be|cháu|chau|con|bà|ba|ông|ong)\s+$',
  caseSensitive: false,
  unicode: true,
);

/// "hoa mai", "cây mai", "tên mai".
final _nounBeforeMai = RegExp(
  r'(?<![\p{L}\p{N}])(?:hoa|cây|cay|cành|canh|chậu|chau|tên|ten)\s+$',
  caseSensitive: false,
  unicode: true,
);

final _clockAfter = RegExp(
  r'^\s*\d{1,2}\s*(?:h|g|giờ|gio|:)',
  caseSensitive: false,
  unicode: true,
);

/// "mai" ở vị trí này là tên người hoặc tên hoa, không phải ngày mai.
bool _isNotTomorrow(RegExpMatch match, String source) {
  final word = match.group(0)!;
  if (word.toLowerCase() != 'mai') {
    return false;
  }
  final before = source.substring(0, match.start);
  if (_nounBeforeMai.hasMatch(before)) {
    return true;
  }
  // Viết hoa giữa câu là tên riêng. Đầu câu, sau dấu chấm hoặc cả câu viết hoa
  // thì chữ hoa không nói lên điều gì.
  final startsSentence = RegExp(r'(?:^|[.!?:\n])\s*$').hasMatch(before);
  if (word == 'Mai' && !startsSentence) {
    return true;
  }
  // "đi chơi với bạn mai 9h": ngay sau là giờ thì là ngày mai.
  return _kinshipBeforeMai.hasMatch(before) &&
      !_clockAfter.hasMatch(source.substring(match.end));
}

/// Chuỗi đang được phân tích; các cụm đã nhận diện sẽ được xóa khỏi nó.
class _Text {
  _Text(this.value);

  String value;

  String before(RegExpMatch match) => value.substring(0, match.start);

  String after(RegExpMatch match) => value.substring(match.end);

  void remove(int start, int end) =>
      value = value.replaceRange(start, end, ' ');

  RegExpMatch? take(RegExp pattern) => takeWhere(pattern, (_) => true);

  RegExpMatch? firstWhere(RegExp pattern, bool Function(RegExpMatch) accept) =>
      pattern.allMatches(value).where(accept).firstOrNull;

  RegExpMatch? takeWhere(RegExp pattern, bool Function(RegExpMatch) accept) {
    final match = firstWhere(pattern, accept);
    if (match != null) {
      remove(match.start, match.end);
    }
    return match;
  }
}
