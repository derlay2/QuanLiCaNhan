import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../database/local_db.dart';
import '../screens/image_crop_screen.dart';
import '../services/image_text_service.dart';
import '../services/settings_service.dart';
import '../services/undo.dart';
import '../utils/assignment_reader.dart';
import '../utils/calendar_image_parser.dart';
import '../utils/deadline_extractor.dart';
import '../utils/ics_codec.dart';
import '../utils/image_crop.dart';
import '../utils/xlsx_reader.dart';
import '../utils/app_log.dart';
import 'undo_bar.dart';

/// Mở bottom sheet để thêm công việc từ nhiều nguồn: văn bản dán vào, file
/// Excel (.xlsx), lịch (.ics), ảnh chụp (OCR), hoặc danh sách có sẵn như thông
/// báo. Chỉ tạo công việc sau khi người dùng chọn và bấm lưu.
///
/// Nếu [initial] được truyền, sheet hiển thị sẵn các công việc đó và ghi nguồn
/// là [sourceLabel].
Future<void> showDeadlineImportSheet(
  BuildContext context, {
  required Future<void> Function() onChanged,
  List<DetectedDeadline>? initial,
  String? sourceLabel,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _DeadlineImportSheet(
      onChanged: onChanged,
      initial: initial,
      sourceLabel: sourceLabel,
    ),
  );
}

class _DeadlineImportSheet extends StatefulWidget {
  const _DeadlineImportSheet({
    required this.onChanged,
    this.initial,
    this.sourceLabel,
  });

  final Future<void> Function() onChanged;
  final List<DetectedDeadline>? initial;
  final String? sourceLabel;

  @override
  State<_DeadlineImportSheet> createState() => _DeadlineImportSheetState();
}

class _DeadlineImportSheetState extends State<_DeadlineImportSheet> {
  final _controller = TextEditingController();
  List<DetectedDeadline> _found = const [];

  /// Số công việc nhận diện được nhưng đã có sẵn trong danh sách.
  int _duplicateCount = 0;
  Set<int> _selected = {};

  /// Tên do người dùng sửa, theo chỉ số trong [_found]. OCR hay sai dấu tiếng
  /// Việt, nên người dùng có thể sửa trước khi lưu.
  final Map<int, String> _titleEdits = {};
  bool _isSaving = false;
  String? _sourceLabel;

  /// Ảnh phân công đang xem, để đổi sang người khác mà không phải chụp lại.
  ({AssignmentReader image, String label})? _people;

  /// Ảnh đang xem và khung đã cắt, để cắt lại mà không phải chụp lại.
  _Photo? _photo;
  bool _isReading = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      _load(initial, label: widget.sourceLabel);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Bỏ các công việc đã có cùng tên và hạn chót, để nhập lại không bị trùng.
  List<DetectedDeadline> _unseen(List<DetectedDeadline> found) =>
      DeadlineExtractor.withoutExisting(found, LocalDb.getAllTasks());

  /// Nạp danh sách từ một nguồn. Mặc định chọn tất cả.
  void _load(List<DetectedDeadline> found, {String? label}) {
    final unseen = _unseen(found);
    setState(() {
      _sourceLabel = label;
      _people = null;
      _duplicateCount = found.length - unseen.length;
      _found = unseen;
      _selected = {for (var i = 0; i < unseen.length; i++) i};
      _titleEdits.clear();
    });
  }

  /// Công việc tại [index], với tên đã sửa nếu có.
  DetectedDeadline _itemAt(int index) {
    final item = _found[index];
    final edited = _titleEdits[index];
    if (edited == null) {
      return item;
    }
    return DetectedDeadline(
      source: item.source,
      title: edited,
      dueDate: item.dueDate,
    );
  }

  Future<void> _editTitle(int index) async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(initial: _itemAt(index).title),
    );
    if (result == null || result.isEmpty || !mounted) {
      return;
    }
    setState(() => _titleEdits[index] = result);
  }

  void _onTextChanged(String value) {
    _photo = null;
    _load(DeadlineExtractor.extract(value));
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      _showMessage('Clipboard không có văn bản.');
      return;
    }
    _controller.text = text;
    _onTextChanged(text);
  }

  Future<void> _pickExcel() async {
    final file = await _pickOne(const ['xlsx']);
    if (file == null) {
      return;
    }
    try {
      final rows = XlsxReader.readRows(await File(file.path!).readAsBytes());
      _controller.clear();
      _photo = null;
      _load(DeadlineExtractor.extractFromRows(rows), label: file.name);
      if (_found.isEmpty) {
        _showMessage(
          'Không tìm thấy công việc có ngày giờ trong ${file.name}.',
        );
      }
    } on FormatException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _pickIcs() async {
    final file = await _pickOne(const ['ics']);
    if (file == null) {
      return;
    }
    try {
      final content = await File(file.path!).readAsString();
      _controller.clear();
      _photo = null;
      _load(IcsCodec.parse(content), label: file.name);
      if (_found.isEmpty) {
        _showMessage(
          'Không có sự kiện nào trong tương lai trong ${file.name}.',
        );
      }
    } on FileSystemException {
      _showMessage('Không đọc được ${file.name}.');
    }
  }

  /// Chụp hoặc chọn ảnh, cho cắt, rồi đưa chữ đọc được cho [use].
  Future<void> _openPhoto(
    ImageSource source,
    Future<void> Function(List<OcrLine> lines) use,
  ) async {
    try {
      final path = await ImageTextService.pickImage(source);
      if (path != null && mounted) {
        await _cropAndRead(_Photo(path, CropArea.whole, use));
      }
    } catch (error, stackTrace) {
      AppLog.error('deadline_import_sheet', error, stackTrace);
      _showMessage('Không mở được ảnh.');
    }
  }

  Future<void> _cropAndRead(_Photo photo) async {
    final area = await showImageCrop(context, photo.path, initial: photo.area);
    if (area == null || !mounted) {
      return;
    }
    setState(() {
      _photo = _Photo(photo.path, area, photo.use);
      _isReading = true;
    });
    try {
      final lines = await ImageTextService.readLines(photo.path, area: area);
      if (!mounted) {
        return;
      }
      setState(() => _isReading = false);
      await photo.use(lines);
    } catch (error, stackTrace) {
      AppLog.error('deadline_import_sheet', error, stackTrace);
      _showMessage('Không nhận diện được chữ trong ảnh.');
    } finally {
      if (mounted && _isReading) {
        setState(() => _isReading = false);
      }
    }
  }

  Future<void> _scanImage(ImageSource source) =>
      _openPhoto(source, (lines) async {
        _controller.text = lines.map((line) => line.text).join('\n');
        final image = AssignmentReader.read(lines);
        final label = source == ImageSource.camera ? 'Ảnh chụp' : 'Ảnh';
        _load(image.everything, label: label);
        if (image.shouldAsk) {
          await _askWhoAmI(image, label);
        } else if (_found.isEmpty) {
          _showMessage('Không nhận ra ngày giờ trong ảnh.');
        }
      });

  /// Ảnh phân công có nhiều người: hỏi người dùng là ai rồi chỉ giữ việc của họ
  /// và việc chung. Bỏ qua câu hỏi thì giữ tất cả.
  Future<void> _askWhoAmI(AssignmentReader image, String label) async {
    final typed = await showDialog<String>(
      context: context,
      builder: (_) =>
          _WhoAmIDialog(image: image, lastName: SettingsService.assignmentName),
    );
    if (!mounted) {
      return;
    }
    if (typed == null) {
      _load(image.everything, label: label);
      setState(() => _people = (image: image, label: label));
      return;
    }
    final matches = image.namesMatching(typed);
    final name = matches.length > 1
        ? await _pickCalendarName(matches)
        : (matches.firstOrNull ?? typed);
    if (name == null || !mounted) {
      return;
    }
    unawaited(SettingsService.setAssignmentName(name));
    _load(image.forPerson(name), label: '$label, việc của $name');
    setState(() => _people = (image: image, label: label));
    if (_found.isEmpty && _duplicateCount == 0) {
      _showMessage('Không thấy việc có ngày giờ của $name.');
    }
  }

  /// Đọc ảnh lịch rồi chỉ lấy các ô có tên hoặc biệt danh người dùng nhập.
  Future<void> _scanCalendarForPerson() async {
    final name = await _askPersonName();
    if (name == null || name.isEmpty) {
      return;
    }
    await _openPhoto(ImageSource.gallery, (lines) async {
      final found = CalendarImageParser.forPerson(
        lines,
        name,
        now: DateTime.now(),
      );
      if (found.isEmpty) {
        _showMessage('Không tìm thấy "$name" trong ảnh lịch.');
        return;
      }

      // Tên trùng nhiều người: để người dùng chọn đúng người trước khi thêm.
      final titles = found.map((d) => d.title).toSet().toList();
      var chosen = found;
      if (titles.length > 1) {
        final picked = await _pickCalendarName(titles);
        if (picked == null || !mounted) {
          return;
        }
        chosen = found.where((d) => d.title == picked).toList();
      }
      _load(chosen, label: 'Lịch ảnh: $name');
    });
  }

  Future<String?> _pickCalendarName(List<String> titles) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Chọn đúng người'),
        children: [
          for (final title in titles)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, title),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(title),
              ),
            ),
        ],
      ),
    );
  }

  Future<String?> _askPersonName() {
    return showDialog<String>(
      context: context,
      builder: (_) => const _PersonNameDialog(),
    );
  }

  Future<PlatformFile?> _pickOne(List<String> extensions) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (picked.isEmpty) {
      return null;
    }
    final file = picked.first;
    if (file.path == null) {
      _showMessage('Không đọc được đường dẫn tệp ${file.name}.');
      return null;
    }
    return file;
  }

  Future<void> _save() async {
    if (_isSaving || _selected.isEmpty) {
      return;
    }
    setState(() => _isSaving = true);
    final chosen = [
      for (var i = 0; i < _found.length; i++)
        if (_selected.contains(i)) _itemAt(i),
    ];
    final ids = <String>[];
    for (final item in chosen) {
      final task = await LocalDb.createTask(
        title: item.title,
        dueDate: item.dueDate,
        historyDescription: 'Nhập từ ${_sourceLabel ?? 'văn bản'}',
      );
      ids.add(task.id);
    }
    // Bảng này đã đóng khi người dùng hoàn tác, nên giữ sẵn hàm tải lại.
    final onChanged = widget.onChanged;
    await onChanged();
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showUndo(
      messenger,
      'Đã thêm ${ids.length} công việc',
      Undo.createdTasks(ids).and(onChanged),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} lúc $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    // useSafeArea của bảng trượt chỉ tránh mép trên; SafeArea ở đây chừa đúng
    // chiều cao thanh điều hướng của máy, và không chừa khi bàn phím đang mở.
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(
            children: [
              // Phần trên cuộn được để nút Thêm luôn còn chỗ khi mở bàn phím.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Nhập công việc',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _isSaving ? null : _pasteFromClipboard,
                            icon: const Icon(Icons.content_paste_rounded),
                            label: const Text('Dán'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Dán tin nhắn, email hoặc danh sách việc, hoặc chọn tệp và ảnh. '
                        'Dòng nào có ngày giờ sẽ thành công việc có hạn chót.',
                        style: TextStyle(color: Colors.black54, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _controller,
                        enabled: !_isSaving,
                        minLines: 3,
                        maxLines: 5,
                        onChanged: _onTextChanged,
                        decoration: InputDecoration(
                          hintText: 'Ví dụ: Nộp báo cáo trước 17h ngày 10/12',
                          filled: true,
                          fillColor: const Color(0xFFF5F7F8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _isSaving ? null : _pickExcel,
                            icon: const Icon(Icons.table_chart_outlined),
                            label: const Text('Excel'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _isSaving ? null : _pickIcs,
                            icon: const Icon(Icons.event_note_outlined),
                            label: const Text('Lịch .ics'),
                          ),
                          if (ImageTextService.isSupported) ...[
                            OutlinedButton.icon(
                              onPressed: _isSaving
                                  ? null
                                  : () => _scanImage(ImageSource.camera),
                              icon: const Icon(Icons.photo_camera_outlined),
                              label: const Text('Chụp ảnh'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _isSaving
                                  ? null
                                  : () => _scanImage(ImageSource.gallery),
                              icon: const Icon(Icons.image_outlined),
                              label: const Text('Chọn ảnh'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _isSaving
                                  ? null
                                  : _scanCalendarForPerson,
                              icon: const Icon(Icons.person_search_outlined),
                              label: const Text('Lịch ảnh theo tên'),
                            ),
                          ],
                        ],
                      ),
                      if (_isReading)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Row(
                            children: [
                              SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 12),
                              Text('Đang đọc chữ trong ảnh...'),
                            ],
                          ),
                        )
                      else ...[
                        if (_sourceLabel != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Nguồn: $_sourceLabel',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ],
                        if (_photo != null || _people != null)
                          Wrap(
                            spacing: 8,
                            children: [
                              if (_photo case final photo?)
                                TextButton.icon(
                                  onPressed: _isSaving
                                      ? null
                                      : () => _cropAndRead(photo),
                                  icon: const Icon(Icons.crop_rounded),
                                  label: const Text('Cắt lại'),
                                ),
                              if (_people case final people?)
                                TextButton.icon(
                                  onPressed: _isSaving
                                      ? null
                                      : () => _askWhoAmI(
                                          people.image,
                                          people.label,
                                        ),
                                  icon: const Icon(
                                    Icons.switch_account_outlined,
                                  ),
                                  label: const Text('Đổi người'),
                                ),
                            ],
                          ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        _found.isEmpty
                            ? (_duplicateCount > 0
                                  ? 'Tất cả $_duplicateCount công việc đã có trong danh sách.'
                                  : 'Chưa nhận diện được công việc có ngày giờ.')
                            : 'Nhận diện ${_found.length} công việc:',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      for (var index = 0; index < _found.length; index++)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: IconButton(
                            tooltip: 'Sửa tên',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _isSaving
                                ? null
                                : () => _editTitle(index),
                          ),
                          value: _selected.contains(index),
                          onChanged: _isSaving
                              ? null
                              : (value) => setState(() {
                                  if (value ?? false) {
                                    _selected.add(index);
                                  } else {
                                    _selected.remove(index);
                                  }
                                }),
                          title: Text(_itemAt(index).title),
                          subtitle: Text(
                            'Hạn: ${_formatDate(_itemAt(index).dueDate)}\n“${_itemAt(index).source}”',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _selected.isEmpty || _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_task_rounded),
                  label: Text('Thêm ${_selected.length} công việc'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hộp thoại sửa tên. Controller nằm trong State để chỉ bị hủy sau khi
/// hộp thoại đã đóng xong, tránh lỗi TextField còn dùng controller đã hủy.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sửa tên công việc'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 160,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

/// Hộp thoại hỏi tên hoặc biệt danh cần tìm trong ảnh lịch. Controller được
/// tạo và huỷ cùng widget, không huỷ ngay sau khi hộp thoại đóng.
class _PersonNameDialog extends StatefulWidget {
  const _PersonNameDialog();

  @override
  State<_PersonNameDialog> createState() => _PersonNameDialogState();
}

class _PersonNameDialogState extends State<_PersonNameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tên hoặc biệt danh'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: 'Ví dụ: Bảy, Nguyễn Văn Bảy',
        ),
        onSubmitted: (text) => Navigator.pop(context, text.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Tìm'),
        ),
      ],
    );
  }
}

/// "Bạn là ai trong danh sách này?". Trả về tên, hoặc `null` khi lấy tất cả.
class _WhoAmIDialog extends StatefulWidget {
  const _WhoAmIDialog({required this.image, required this.lastName});

  final AssignmentReader image;
  final String lastName;

  @override
  State<_WhoAmIDialog> createState() => _WhoAmIDialogState();
}

class _WhoAmIDialogState extends State<_WhoAmIDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty || !widget.image.knows(name)) {
      setState(
        () => _error = name.isEmpty
            ? 'Bạn chọn hoặc gõ tên nhé'
            : 'Không thấy tên này trong ảnh',
      );
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.image.namesMatching(widget.lastName);
    final names = {...last, ...widget.image.names};
    return AlertDialog(
      scrollable: true,
      title: const Text('Bạn là ai trong danh sách này?'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('App chỉ giữ việc của bạn và việc chung của cả nhóm.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final name in names)
                ActionChip(
                  avatar: last.contains(name)
                      ? const Icon(Icons.history_rounded)
                      : null,
                  label: Text(name),
                  onPressed: () => Navigator.of(context).pop(name),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Hoặc gõ tên của bạn',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Lấy tất cả'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Lọc')),
      ],
    );
  }
}

class _Photo {
  const _Photo(this.path, this.area, this.use);

  final String path;
  final CropArea area;

  /// Làm gì với chữ đọc được; cắt lại thì làm lại đúng việc này.
  final Future<void> Function(List<OcrLine> lines) use;
}
