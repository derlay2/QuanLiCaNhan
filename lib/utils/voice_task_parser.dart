import 'task_options.dart';

class ParsedVoiceTask {
  const ParsedVoiceTask({
    required this.title,
    this.dueDate,
    this.priority,
    this.priorityInferred = false,
    this.useAlarm,
    this.recurrence,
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

  bool get hasSuggestions =>
      dueDate != null ||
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

  static ParsedVoiceTask parse(String input, {DateTime? now}) {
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
    if (text.take(
          _re(
            r'không gấp|khong gap|không quan trọng|khong quan trong|'
            r'khi nào rảnh|khi rảnh|lúc rảnh|khi ranh|luc ranh|'
            r'ưu tiên thấp|uu tien thap|thong thả|thong tha',
          ),
        ) !=
        null) {
      priority = TaskPriority.low;
    } else if (text.take(
          _re(r'ưu tiên (?:vừa|trung bình)|uu tien (?:vua|trung binh)'),
        ) !=
        null) {
      priority = TaskPriority.medium;
    } else {
      final highPattern = _re(
        r'rất gấp|gấp lắm|khẩn cấp|khan cap|khẩn|gấp|gap|hỏa tốc|hoa toc|'
        r'quan trọng|quan trong|ưu tiên cao|uu tien cao|ngay lập tức|'
        r'ngay lap tuc|cần làm ngay|can lam ngay|urgent',
      );
      if (text.take(highPattern) != null) {
        priority = TaskPriority.high;
        // Bỏ các từ lặp lại như "gấp, quan trọng".
        while (text.take(highPattern) != null) {}
      }
    }

    // --- Khoảng thời gian tương đối: "trong 3 tiếng nữa", "sau 30 phút" -----
    DateTime? exactDue;
    int? dayOffset;
    final durationPattern = RegExp(
      '$_start(?:(trong(?: vòng| vong)?|sau|còn|con)\\s+)?'
      '($_durationNumber)\\s*'
      '(phút|phut|p|tiếng|tieng|giờ|gio|h|ngày|ngay|tuần|tuan)'
      '(?:\\s*(rưỡi|ruoi))?'
      '(?:\\s+(nữa|nua|tới|toi))?$_end',
      caseSensitive: false,
      unicode: true,
    );
    final duration = text.takeWhere(
      durationPattern,
      // Không có "trong/sau" hoặc "nữa/tới" thì "3 giờ" là giờ đồng hồ.
      (match) => match.group(1) != null || match.group(5) != null,
    );
    if (duration != null) {
      final amount = _durationValue(duration.group(2)!);
      final unit = duration.group(3)!.toLowerCase();
      final half = duration.group(4) != null ? 0.5 : 0.0;
      if (unit.startsWith('ng')) {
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
      r'(sáng|trưa|trua|chiều|chieu|tối|đêm)(?:\s+(nay|mai))?|'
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

    final relativeDay = text.take(
      _re(
        r'hôm nay|hom nay|ngày mai|ngay mai|mai|ngày kia|ngay kia|ngày mốt|'
        r'ngay mot|tuần sau|tuần tới|tuan sau|tuan toi',
      ),
    );
    if (relativeDay != null) {
      final phrase = _fold(relativeDay.group(0)!);
      date = addDays(switch (phrase) {
        final p when p.contains('mai') => 1,
        final p when p.contains('kia') || p.contains('mot') => 2,
        final p when p.contains('tuan') => 7,
        _ => 0,
      });
    }

    // "tối nay", "sáng mai"...
    final periodMatch = text.take(periodPattern);
    if (periodMatch != null) {
      period = periodOf(periodMatch);
      final dayWord = dayWordOf(periodMatch);
      if (dayWord != null) {
        date = addDays(_fold(dayWord) == 'mai' ? 1 : 0);
      }
    }

    final weekday = text.take(
      _re(
        r'(?:thứ|thu)\s*(2|3|4|5|6|7|hai|ba|tư|tu|năm|nam|sáu|sau|bảy|bay)|'
        r'chủ nhật|chu nhat',
      ),
    );
    if (weekday != null) {
      final target = _weekdayValue(weekday.group(1));
      var diff = (target - currentTime.weekday) % 7;
      if (diff == 0) {
        diff = 7;
      }
      date = addDays(diff);
    }

    // Dạng "ngày 15", "ngày 15 tháng 9", "ngày 15/9[/2026]" hoặc "15/9[/2026]".
    final dayMonth = text.take(
      _re(
        r'(?:(?:ngày|ngay)\s+(\d{1,2})(?:\s+(?:tháng|thang)\s+(\d{1,2}))?'
        r'(?:\s+(?:năm|nam)\s+(\d{4}))?(?:/(\d{1,2})(?:/(\d{4}))?)?'
        r'|(\d{1,2})/(\d{1,2})(?:/(\d{4}))?)',
      ),
    );
    if (dayMonth != null) {
      final day = int.parse(dayMonth.group(1) ?? dayMonth.group(6)!);
      final month =
          int.tryParse(
            dayMonth.group(2) ?? dayMonth.group(4) ?? dayMonth.group(7) ?? '',
          ) ??
          currentTime.month;
      final year =
          int.tryParse(
            dayMonth.group(3) ?? dayMonth.group(5) ?? dayMonth.group(8) ?? '',
          ) ??
          currentTime.year;
      date = DateTime(year, month, day);
    }

    // --- Giờ đồng hồ: "lúc 8 giờ 30", "3 giờ chiều", "14:30" ------------
    int? hour;
    int? minute;
    final clock = text.take(
      RegExp(
        '$_start(?:(?:lúc|luc|vào|vao|khoảng|khoang)\\s+)?'
        '(?:($_clockNumber)\\s*(?:giờ|gio|g|h)'
        '(?:\\s*(kém|kem))?'
        '(?:\\s*(rưỡi|ruoi|\\d{1,2}|$_clockNumber))?'
        '(?:\\s*(?:phút|phut|p))?'
        '|(\\d{1,2})[:.](\\d{2}))$_end',
        caseSensitive: false,
        unicode: true,
      ),
    );
    if (clock != null) {
      if (clock.group(4) != null) {
        hour = int.parse(clock.group(4)!);
        minute = int.parse(clock.group(5)!);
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
      final trailingPeriod = text.take(periodPattern);
      if (trailingPeriod != null) {
        period = periodOf(trailingPeriod);
      }
    }
    if (period != null) {
      if (hour != null) {
        hour = _applyPeriod(hour, period);
      } else {
        hour = _defaultHour(period);
        minute = 0;
      }
    }

    // --- Ghép hạn chót -----------------------------------------------------
    DateTime? dueDate = exactDue;
    if (dueDate == null && (date != null || hour != null)) {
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
    );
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
      'và|va|để|de|cho)$_end)+|'
      '(?:\\s|[,.;:!?-]|$_start(?:lúc|luc|vào|vao|trước|truoc|trong|sau|'
      'nữa|nua|và|va|để|de|cho|nhé|nhe|nha))+\$',
      caseSensitive: false,
      unicode: true,
    );
    var cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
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
      'dem' when hour >= 7 && hour < 12 => hour + 12,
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

/// Chuỗi đang được phân tích; các cụm đã nhận diện sẽ được xóa khỏi nó.
class _Text {
  _Text(this.value);

  String value;

  RegExpMatch? take(RegExp pattern) => takeWhere(pattern, (_) => true);

  RegExpMatch? takeWhere(RegExp pattern, bool Function(RegExpMatch) accept) {
    for (final match in pattern.allMatches(value)) {
      if (accept(match)) {
        value = value.replaceRange(match.start, match.end, ' ');
        return match;
      }
    }
    return null;
  }
}
