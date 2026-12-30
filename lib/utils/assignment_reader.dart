import 'calendar_image_parser.dart';
import 'deadline_extractor.dart';
import 'vietnamese_text.dart';
import 'voice_task_parser.dart';

/// Một việc trên ảnh phân công và những người được giao.
class AssignedTask {
  const AssignedTask(
    this.task, {
    this.people = const [],
    this.forEveryone = false,
  });

  final DetectedDeadline task;
  final List<String> people;

  /// Giao cho "Cả nhóm", "Mọi người".
  final bool forEveryone;
}

/// Đọc ảnh phân công: việc nào của ai. Nhận ba kiểu trình bày: mỗi dòng một
/// việc ("Minh: Viết báo cáo 17h 2/1"), bảng có cột tên, và lịch dạng ô.
///
/// Chỉ dùng luật trên chữ đã nhận diện, không gửi gì ra ngoài.
class AssignmentReader {
  AssignmentReader._({
    required this.everything,
    required this.tasks,
    required this.names,
  });

  /// Mọi việc có ngày giờ trên ảnh, kể cả việc không rõ của ai.
  final List<DetectedDeadline> everything;
  final List<AssignedTask> tasks;

  /// Tên tìm thấy trên ảnh, theo thứ tự xuất hiện.
  final List<String> names;

  /// Có từ hai người trở lên thì mới đáng hỏi "bạn là ai".
  bool get shouldAsk =>
      names.length > 1 || (names.isNotEmpty && tasks.any((t) => t.forEveryone));

  static AssignmentReader read(List<OcrLine> lines, {DateTime? now}) {
    final current = now ?? DateTime.now();
    return _fromCalendar(lines, current) ??
        _fromTable(lines, current) ??
        _fromList(lines, current);
  }

  /// Tên trên ảnh khớp với [query]. Gõ đúng nguyên tên thì chỉ ra tên đó; gõ một
  /// phần ("Minh") có thể ra nhiều người ("Minh Anh", "Lê Minh").
  List<String> namesMatching(String query) {
    final wanted = _fold(query);
    if (wanted.isEmpty) {
      return const [];
    }
    final exact = names.where((n) => _fold(n) == wanted).toList();
    return exact.isNotEmpty
        ? exact
        : names.where((n) => _hasPhrase(n, wanted)).toList();
  }

  /// [query] có trong ảnh, là tên đã nhận ra hoặc chỉ là chữ trong dòng việc.
  bool knows(String query) =>
      namesMatching(query).isNotEmpty ||
      tasks.any((t) => _hasPhrase(t.task.source, _fold(query)));

  /// Việc của [name] và việc chung của cả nhóm.
  List<DetectedDeadline> forPerson(String name) {
    final wanted = _fold(name);
    final known = names.any((n) => _fold(n) == wanted);
    return [
      for (final item in tasks)
        if (item.forEveryone ||
            (known
                ? item.people.any((p) => _fold(p) == wanted)
                : _hasPhrase(item.task.source, wanted)))
          item.task,
    ];
  }

  // -------------------------------------------------------------------- Tên

  static final _space = RegExp(r'\s+');
  static final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  static const _nameWord = r'\p{Lu}\p{L}*';
  static final _onlyName = RegExp(
    '^$_nameWord(?:\\s+$_nameWord){0,3}\$',
    unicode: true,
  );
  static final _leadingName = RegExp(
    '^$_nameWord(?:\\s+$_nameWord){0,3}(?![\\p{L}\\p{N}])',
    unicode: true,
  );
  static final _between = RegExp(r'\s*[,&+/]\s*|\s+(?:và|va)\s+');

  /// Mở đầu dòng bằng các từ này là nhãn, không phải tên người.
  static const _labels = {
    'thứ', 'ngày', 'tuần', 'tháng', 'nhóm', 'buổi', 'môn', 'bài', 'phần', //
    'chương', 'lưu', 'ghi', 'hạn', 'deadline', 'thời', 'địa', 'nội', 'chủ', //
    'yêu', 'việc', 'lịch', 'họp', 'phòng', 'lớp', 'link', 'note', 'email', //
    'giờ', 'từ', 'đến', 'các', 'những', 'kính', 'gửi', 'thông', 'kế', 'mục', //
    'kết', 'báo', 'đề', 'dự', 'trước', 'sau', 'lúc', 'khi', 'nộp', 'học', //
    'thi', 'kiểm', 'tiếng', 'toán', 'vật', 'hóa', 'cách', 'chi', 'bảng', //
    'sáng', 'trưa', 'chiều', 'tối', 'hôm', 'cn', 'stt', 'todo',
  };
  static const _everyone = {
    'ca nhom', 'ca lop', 'ca doi', 'ca team', 'moi nguoi', 'tat ca', //
    'toan nhom', 'toan bo', 'toan doi', 'team', 'moi thanh vien', 'chung',
  };

  static String _fold(String text) => _word
      .allMatches(foldVietnamese(text))
      .map((match) => match.group(0)!)
      .join(' ');

  static bool _hasPhrase(String text, String folded) =>
      folded.isNotEmpty && ' ${_fold(text)} '.contains(' $folded ');

  static bool _isEveryone(String text) => _everyone.contains(_fold(text));

  /// Tách "Minh, Lan và Khoa". `null` khi không phải danh sách tên.
  static ({List<String> people, bool everyone})? _owners(String text) {
    final cleaned = text.trim().replaceAll(_space, ' ');
    if (_isEveryone(cleaned)) {
      return (people: const [], everyone: true);
    }
    final people = cleaned.split(_between);
    return people.isNotEmpty && people.every(_isName)
        ? (people: people, everyone: false)
        : null;
  }

  static bool _isName(String text) {
    if (!_onlyName.hasMatch(text)) {
      return false;
    }
    final lower = text.toLowerCase();
    return !_labels.contains(lower.split(_space).first) &&
        !lower.startsWith('công việc');
  }

  /// Tên theo thứ tự xuất hiện; "Minh" và "Mình" (đọc sai dấu) là một.
  static List<String> _distinct(Iterable<AssignedTask> tasks) {
    final seen = <String>{};
    return [
      for (final task in tasks)
        for (final name in task.people)
          if (seen.add(_fold(name))) name,
    ];
  }

  static String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  // ---------------------------------------------------- Mỗi dòng một việc

  static final _bullet = RegExp(
    r'^[^\p{L}\p{N}]+|^\d{1,2}\s*[.)]\s*',
    unicode: true,
  );
  static final _labelled = RegExp(r'^(.{2,60}?)\s*(?:[:：]|\s[-–—]\s)\s*(.*)$');

  static AssignmentReader _fromList(List<OcrLine> lines, DateTime now) {
    final texts = [
      for (final line in lines)
        line.text.replaceFirst(_bullet, '').replaceAll(_space, ' ').trim(),
    ];
    // Vòng đầu tìm tên có dấu hai chấm; vòng sau nhận cả dòng mà ảnh chụp làm
    // mất dấu hai chấm ("Minh Viết báo cáo").
    final known = <String>[
      for (final text in texts)
        if (_labelled.firstMatch(text) case final match?)
          ...?_owners(match.group(1)!)?.people,
    ]..sort((a, b) => b.length.compareTo(a.length));

    final blocks = <_Block>[];
    _Block? open;
    for (final text in texts) {
      if (text.isEmpty) {
        continue;
      }
      final owned = _ownedLine(text, known);
      if (owned != null) {
        blocks.add(open = owned);
        continue;
      }
      final last = open;
      if (last == null) {
        continue;
      }
      if (last.heading) {
        // "Minh:" đứng riêng, các dòng dưới là việc của Minh.
        last.lines.add(text);
      } else if (_continues(last.lines.last, text, now)) {
        last.lines.last = '${last.lines.last} $text';
      } else {
        open = null;
      }
    }

    final tasks = [
      for (final block in blocks)
        for (final line in block.lines)
          for (final task in DeadlineExtractor.extract(line, now: now))
            AssignedTask(
              DetectedDeadline(
                source: '${block.label}: ${task.source}',
                title: _capitalize(task.title),
                dueDate: task.dueDate,
              ),
              people: block.people,
              forEveryone: block.everyone,
            ),
    ];
    return AssignmentReader._(
      everything: DeadlineExtractor.extract(
        lines.map((line) => line.text).join('\n'),
        now: now,
      ),
      tasks: tasks,
      names: _distinct([
        for (final block in blocks)
          AssignedTask(_nothing, people: block.people),
      ]),
    );
  }

  static final _nothing = DetectedDeadline(
    source: '',
    title: '',
    dueDate: DateTime(0),
  );

  static _Block? _ownedLine(String text, List<String> known) {
    final match = _labelled.firstMatch(text);
    final owners = match == null ? null : _owners(match.group(1)!);
    if (owners != null) {
      return _Block(match!.group(1)!, owners.people, owners.everyone, [
        if (match.group(2)!.isNotEmpty) match.group(2)!,
      ]);
    }
    final folded = foldVietnamese(text);
    for (final name in [...known, 'Cả nhóm', 'Mọi người']) {
      final start = foldVietnamese(name);
      if (folded.startsWith('$start ') && folded.length > start.length + 1) {
        final everyone = _isEveryone(name);
        return _Block(name, everyone ? const [] : [name], everyone, [
          text.substring(name.length).replaceFirst(_bullet, '').trim(),
        ]);
      }
    }
    return null;
  }

  /// Dòng dài bị ngắt đôi: dòng sau chỉ có ngày giờ, hoặc dòng trước chưa có.
  static bool _continues(String previous, String next, DateTime now) {
    final after = VoiceTaskParser.parse(next, now: now);
    if (after.dueDate == null) {
      return false;
    }
    return after.title.trim().isEmpty ||
        VoiceTaskParser.parse(previous, now: now).dueDate == null;
  }

  // ------------------------------------------------------------------- Bảng

  static const _nameHeaders = {
    'ten', 'ho ten', 'ho va ten', 'nguoi', 'nguoi lam', 'nguoi thuc hien', //
    'nguoi phu trach', 'phu trach', 'thanh vien', 'nguoi nhan', 'thuc hien', //
    'nguoi duoc giao',
  };
  static final _taskHeader = RegExp(r'\b(?:viec|nhiem vu|noi dung|task)\b');
  static final _ignoredHeader = RegExp(
    r'^(?:stt|tt|so|no|ghi chu|trang thai)?$',
  );

  static AssignmentReader? _fromTable(List<OcrLine> lines, DateTime now) {
    for (final nameHeader in lines) {
      // Ảnh chụp hay gộp hai ô sát nhau thành một: "STT Họ tên", "1 Minh".
      final header = _fold(
        nameHeader.text,
      ).replaceFirst(RegExp(r'^(?:stt|tt|so) '), '');
      if (!_nameHeaders.contains(header)) {
        continue;
      }
      final height = nameHeader.bottom - nameHeader.top;
      final headers =
          lines
              .where((l) => (l.centerY - nameHeader.centerY).abs() < height)
              .toList()
            ..sort((a, b) => a.centerX.compareTo(b.centerX));
      if (!headers.any((h) => _taskHeader.hasMatch(_fold(h.text)))) {
        continue;
      }
      OcrLine columnOf(OcrLine cell) => headers.reduce(
        (a, b) => _distance(a, cell) <= _distance(b, cell) ? a : b,
      );

      final cells = lines.where((l) => l.centerY > nameHeader.bottom).toList();
      final rows = [
        for (final cell in cells)
          if (identical(columnOf(cell), nameHeader))
            if (_owners(_withoutNumber(cell.text)) case final owners?)
              (anchor: cell, owners: owners, cells: <OcrLine>[]),
      ];
      if (rows.isEmpty) {
        continue;
      }
      for (final cell in cells) {
        final column = columnOf(cell);
        if (identical(column, nameHeader) ||
            _ignoredHeader.hasMatch(_fold(column.text))) {
          continue;
        }
        rows
            .reduce(
              (a, b) =>
                  (a.anchor.centerY - cell.centerY).abs() <=
                      (b.anchor.centerY - cell.centerY).abs()
                  ? a
                  : b,
            )
            .cells
            .add(cell);
      }

      final tasks = <AssignedTask>[];
      for (final row in rows) {
        // Ô dài xuống dòng: ghép lại từ trên xuống.
        String join(bool Function(OcrLine column) wanted) =>
            (row.cells.where((c) => wanted(columnOf(c))).toList()..sort(
                  (a, b) => a.centerY == b.centerY
                      ? a.centerX.compareTo(b.centerX)
                      : a.centerY.compareTo(b.centerY),
                ))
                .map((c) => c.text.trim())
                .join(' ');
        bool isTask(OcrLine column) => _taskHeader.hasMatch(_fold(column.text));
        final found = DeadlineExtractor.extractFromRows([
          [join(isTask), join((column) => !isTask(column))],
        ], now: now);
        for (final task in found) {
          tasks.add(
            AssignedTask(
              DetectedDeadline(
                source: '${_withoutNumber(row.anchor.text)}: ${task.source}',
                title: _capitalize(task.title),
                dueDate: task.dueDate,
              ),
              people: row.owners.people,
              forEveryone: row.owners.everyone,
            ),
          );
        }
      }
      return AssignmentReader._(
        everything: [
          for (final item in tasks) _withOwner(item, item.task.source),
        ],
        tasks: tasks,
        names: _distinct([
          for (final row in rows)
            AssignedTask(_nothing, people: row.owners.people),
        ]),
      );
    }
    return null;
  }

  static String _withoutNumber(String cell) =>
      cell.replaceFirst(RegExp(r'^\s*\d+[\s.)]+'), '').trim();

  static DetectedDeadline _withOwner(AssignedTask item, String source) =>
      DetectedDeadline(
        source: source,
        title: '${source.split(':').first}: ${item.task.title}',
        dueDate: item.task.dueDate,
      );

  /// Khoảng cách ngang giữa tiêu đề cột và một ô, 0 khi chúng chồng lên nhau.
  static double _distance(OcrLine header, OcrLine cell) {
    if (cell.left <= header.right && cell.right >= header.left) {
      return 0;
    }
    return cell.left > header.right
        ? cell.left - header.right
        : header.left - cell.right;
  }

  // ------------------------------------------------------------ Lịch dạng ô

  static AssignmentReader? _fromCalendar(List<OcrLine> lines, DateTime now) {
    final events = CalendarImageParser.events(
      lines,
      now: now,
    ).where((event) => !event.dueDate.isBefore(now)).toList();
    if (events.isEmpty) {
      return null;
    }
    // "Minh trực lab", "Lan trực lab": cùng phần sau, khác phần đầu, nên phần
    // đầu là tên. "Gọi điện" chỉ có một lần thì không phải tên.
    final leads = [
      for (final event in events)
        _leadingName.firstMatch(event.title)?.group(0) ?? '',
    ];
    final restOwners = <String, Set<String>>{};
    final counts = <String, int>{};
    for (var i = 0; i < events.length; i++) {
      final rest = _fold(events[i].title.substring(leads[i].length));
      restOwners.putIfAbsent(rest, () => {}).add(_fold(leads[i]));
      counts.update(_fold(leads[i]), (n) => n + 1, ifAbsent: () => 1);
    }

    final tasks = <AssignedTask>[];
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final lead = leads[i];
      final rest = event.title.substring(lead.length).trim();
      final isName =
          lead.isNotEmpty &&
          _isName(lead) &&
          (rest.isEmpty ||
              restOwners[_fold(rest)]!.length > 1 ||
              counts[_fold(lead)]! > 1);
      tasks.add(
        AssignedTask(
          DetectedDeadline(
            source: event.source,
            title: isName && rest.isNotEmpty ? _capitalize(rest) : event.title,
            dueDate: event.dueDate,
          ),
          people: [if (isName) lead],
          forEveryone: _everyone.any(
            (word) => ' ${_fold(event.title)} '.startsWith(' $word '),
          ),
        ),
      );
    }
    return AssignmentReader._(
      everything: events,
      tasks: tasks,
      names: _distinct(tasks),
    );
  }
}

class _Block {
  _Block(this.label, this.people, this.everyone, this.lines)
    : heading = lines.isEmpty;

  final String label;
  final List<String> people;
  final bool everyone;
  final List<String> lines;

  /// Chỉ có tên, việc nằm ở các dòng dưới.
  final bool heading;
}
