import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../ai/email_summarizer.dart';
import '../services/gmail_notification_service.dart';
import '../services/local_assistant_llm.dart';
import '../utils/deadline_extractor.dart';
import '../utils/gmail_notification_digest.dart';
import 'deadline_import_sheet.dart';
import '../utils/app_log.dart';
import 'model_download_dialog.dart';

/// Thông báo từ điện thoại trên một thẻ gọn: quét khi bấm nút cập nhật, lọc theo
/// ứng dụng, tóm tắt, và mở từng thông báo để xem nội dung đầy đủ.
class EmailSummaryPanel extends StatefulWidget {
  const EmailSummaryPanel({super.key});

  @override
  State<EmailSummaryPanel> createState() => _EmailSummaryPanelState();
}

enum _Menu { clear }

class _EmailSummaryPanelState extends State<EmailSummaryPanel>
    with WidgetsBindingObserver {
  bool _isLoading = true;
  bool _hasAccess = false;
  String? _error;
  List<GmailNotification> _notifications = [];

  /// Ứng dụng đang chọn để lọc danh sách. Để trống là xem tất cả.
  Set<String> _filter = {};
  List<String> _summaryLines = [];
  int _summaryDone = 0;
  int _summaryTotal = 0;
  bool _summarizing = false;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  GmailNotificationDigest get _digest =>
      GmailNotificationDigest.create(_notifications, packages: _filter);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  /// Tải lại danh sách đã lưu. Không đọc thanh thông báo, xem [_scan].
  Future<void> _refresh() async {
    if (!_isAndroid) {
      if (mounted) {
        setState(() {
          _hasAccess = false;
          _notifications = [];
          _isLoading = false;
        });
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final hasAccess = await GmailNotificationService.hasNotificationAccess();
      final notifications = hasAccess
          ? await GmailNotificationService.getNotifications()
          : <GmailNotification>[];
      if (!mounted) {
        return;
      }
      setState(() {
        _hasAccess = hasAccess;
        _notifications = notifications;
        // Bỏ bộ lọc của ứng dụng không còn thông báo, kẻo danh sách trống trơn.
        _filter = _filter.intersection({
          for (final item in notifications) item.packageName,
        });
        _isLoading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// Tóm tắt từng thông báo (tối đa [EmailSummarizer.maxSummarized] cái mới nhất)
  /// bằng model trên máy, mỗi thông báo một lần gọi và ra đúng một dòng. Nếu model
  /// không viết được câu đáng tin cho thông báo nào, dòng đó giữ nguyên tiêu đề
  /// và nội dung gốc, nên không thông báo nào biến mất khỏi bản tóm tắt.
  Future<void> _summarize() async {
    // Không tải model thì vẫn hiện nguyên văn từng thông báo.
    var modelUnavailable = false;
    try {
      modelUnavailable = !await confirmModelDownload(context);
    } catch (error, stackTrace) {
      AppLog.error('email_summary_panel', error, stackTrace);
      modelUnavailable = true;
    }
    if (!mounted) {
      return;
    }
    final targets = EmailSummarizer.summarizeTargets(_digest.notifications);
    setState(() {
      _summarizing = true;
      _summaryLines = [];
      _summaryDone = 0;
      _summaryTotal = targets.length;
    });
    try {
      for (final item in targets) {
        final source = EmailSummarizer.lineFor(item);
        String? sentence;
        final stopwatch = Stopwatch()..start();
        if (!modelUnavailable) {
          try {
            sentence = await LocalAssistantLlm.replyChecked(
              EmailSummarizer.promptForOne(item),
              source: source,
              instruction: LocalAssistantLlm.itemInstruction,
              requireSourceWords: true,
            );
          } catch (error, stackTrace) {
            AppLog.error('email_summary_panel', error, stackTrace);
            modelUnavailable = true;
          }
        }
        stopwatch.stop();
        if (kDebugMode) {
          debugPrint(
            '[bench] tom tat ${_summaryDone + 1}/$_summaryTotal: '
            '${stopwatch.elapsedMilliseconds} ms, '
            '${sentence != null ? 'model' : 'giu nguyen'}',
          );
        }
        if (!mounted) {
          return;
        }
        setState(() {
          _summaryLines = [
            ..._summaryLines,
            sentence != null ? '• $sentence' : '• $source',
          ];
          _summaryDone++;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _summarizing = false);
      }
    }
  }

  /// Mở sheet để người dùng chọn hạn chót cần thêm. Không tự tạo công việc.
  void _findDeadlines() {
    final found = DeadlineExtractor.extractFromRows([
      for (final item in _digest.notifications) [item.title, item.body],
    ]);
    if (found.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Không tìm thấy hạn chót trong thông báo.'),
          ),
        );
      return;
    }
    showDeadlineImportSheet(
      context,
      onChanged: () async {},
      initial: found,
      sourceLabel: 'Thông báo điện thoại',
    );
  }

  Future<void> _openAccessSettings() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đọc thông báo trên máy'),
        content: const Text(
          'Ứng dụng chỉ đọc khi bạn bấm nút cập nhật. Khi đó ứng dụng lấy '
          'tiêu đề và nội dung của mọi thông báo đang hiện trên thanh thông '
          'báo, từ tất cả ứng dụng. Thông báo trông giống mã OTP được bỏ qua.\n\n'
          'Thông báo được lưu trên thiết bị, chưa mã hóa, tối đa 500 mục và '
          'tự xóa sau 30 ngày.\n\n'
          'Không có gì được gửi lên mạng hay bên ngoài. Tóm tắt do model '
          'chạy trên máy tạo ra.\n\n'
          'Bạn có thể xóa dữ liệu đã lưu hoặc thu hồi quyền bất cứ lúc nào '
          'trong Cài đặt thông báo của Android.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      await GmailNotificationService.openNotificationAccessSettings();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  Future<void> _clearLocalData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa thông báo đã lưu?'),
        content: const Text(
          'Các thông báo đã lưu trên thiết bị này sẽ bị xóa. '
          'Quyền truy cập thông báo không bị thay đổi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await GmailNotificationService.clearNotifications();
    await _refresh();
  }

  void _showFull(GmailNotification item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.title.isEmpty ? '(Không có tiêu đề)' : item.title),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${NotificationSource.labelOf(item)} · '
                '${_fullDate(item.receivedAt)}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Text(
                item.body.isEmpty
                    ? 'Ứng dụng này không cung cấp nội dung xem trước.'
                    : item.body,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// Giờ nếu là hôm nay, ngày/tháng nếu khác.
  String _shortTime(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final isToday =
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    return isToday
        ? '${_two(local.hour)}:${_two(local.minute)}'
        : '${_two(local.day)}/${_two(local.month)}';
  }

  String _fullDate(DateTime date) {
    final local = date.toLocal();
    return '${_two(local.day)}/${_two(local.month)}/${local.year} '
        '${_two(local.hour)}:${_two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final digest = _digest;
    final shown = digest.highlights;
    final hidden = digest.count - shown.length;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(digest.count),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 6, right: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            const SizedBox(height: 4),
            if (!_isAndroid)
              _hint('Chỉ đọc được trên Android.')
            else if (!_hasAccess && !_isLoading)
              _needAccess()
            else if (_hasAccess) ...[
              _sourceChips(),
              const SizedBox(height: 6),
              if (shown.isEmpty)
                _hint(
                  'Chưa có thông báo trong 7 ngày. Bấm nút quét ở góc trên để '
                  'lấy các thông báo đang hiện.',
                )
              else ...[
                _actions(),
                if (_summarizing || _summaryLines.isNotEmpty) _summaryBox(),
                const SizedBox(height: 2),
                for (final item in shown) _row(item),
                if (hidden > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '+ $hidden thông báo khác',
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ],
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  error,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(int count) {
    return Row(
      children: [
        const Icon(Icons.mark_email_unread_outlined, size: 20),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Thông báo điện thoại',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        if (_hasAccess && count > 0)
          Text(
            '$count · 7 ngày',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
        IconButton(
          tooltip: 'Quét thông báo',
          visualDensity: VisualDensity.compact,
          onPressed: _isLoading ? null : _scan,
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
        if (_hasAccess && _notifications.isNotEmpty)
          PopupMenuButton<_Menu>(
            tooltip: 'Thêm',
            icon: const Icon(Icons.more_vert, size: 20),
            onSelected: (_) => _clearLocalData(),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _Menu.clear,
                child: Text('Xóa thông báo đã lưu'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(text, style: const TextStyle(fontSize: 13)),
  );

  Widget _needAccess() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Cho phép đọc thông báo để quét thanh thông báo khi bạn bấm nút.',
            style: TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.tonal(
          onPressed: _openAccessSettings,
          child: const Text('Cấp quyền'),
        ),
      ],
    );
  }

  Widget _sourceChips() {
    final sources = NotificationSource.of(
      GmailNotificationDigest.create(_notifications).notifications,
    );
    if (sources.length < 2) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final source in sources)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(source.label),
                selected: _filter.contains(source.packageName),
                onSelected: (selected) => setState(
                  () => _filter = selected
                      ? {..._filter, source.packageName}
                      : ({..._filter}..remove(source.packageName)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions() {
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: _summarizing ? null : _summarize,
            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: Text(
              _summarizing
                  ? 'Đang tóm tắt $_summaryDone/$_summaryTotal...'
                  : 'Tóm tắt tất cả',
            ),
          ),
        ),
        const SizedBox(width: 6),
        TextButton.icon(
          onPressed: _findDeadlines,
          icon: const Icon(Icons.event_available_outlined, size: 18),
          label: const Text('Hạn chót'),
        ),
      ],
    );
  }

  /// Lấy mọi thông báo đang hiện trên thanh thông báo rồi tải lại danh sách.
  Future<void> _scan() async {
    NotificationScan? scan;
    if (_hasAccess) {
      setState(() => _isLoading = true);
      try {
        scan = await GmailNotificationService.scan();
      } catch (error, stackTrace) {
        AppLog.error('email_summary_panel', error, stackTrace);
      }
    }
    final hadAccess = _hasAccess;
    await _refresh();
    if (!mounted || !hadAccess) {
      return;
    }
    final skipped = scan?.skippedOtp ?? 0;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            scan == null
                ? 'Chưa kết nối được với thanh thông báo. Hãy bấm lại sau vài '
                      'giây.'
                : 'Đã lấy ${scan.saved} thông báo từ ${scan.apps} ứng dụng.'
                      '${skipped > 0 ? ' Bỏ qua $skipped tin có mã OTP.' : ''}',
          ),
        ),
      );
  }

  Widget _summaryBox() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4F7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in _summaryLines) ...[
            Text(line, style: const TextStyle(height: 1.4, fontSize: 13)),
            const SizedBox(height: 6),
          ],
          if (_summarizing && _summaryLines.isEmpty)
            const Text(
              'Đang đọc thông báo...',
              style: TextStyle(height: 1.4, fontSize: 13),
            ),
          if (!_summarizing && _summaryLines.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Trợ lý trên máy, có thể sai. Đối chiếu với danh sách bên dưới.',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(GmailNotification item) {
    final preview = item.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    return InkWell(
      onTap: () => _showFull(item),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title.isEmpty ? '(Không có tiêu đề)' : item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    preview.isEmpty
                        ? '${NotificationSource.labelOf(item)} · không có xem trước'
                        : preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _shortTime(item.receivedAt),
              style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
