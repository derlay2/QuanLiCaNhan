import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../ai/email_summarizer.dart';
import '../services/gmail_notification_service.dart';
import '../services/local_assistant_llm.dart';
import '../utils/gmail_notification_digest.dart';

class EmailSummaryPanel extends StatefulWidget {
  const EmailSummaryPanel({super.key});

  @override
  State<EmailSummaryPanel> createState() => _EmailSummaryPanelState();
}

class _EmailSummaryPanelState extends State<EmailSummaryPanel>
    with WidgetsBindingObserver {
  bool _isLoading = true;
  bool _hasAccess = false;
  String? _error;
  List<GmailNotification> _notifications = [];
  String _summary = '';
  bool _summarizing = false;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  GmailNotificationDigest get _digest =>
      GmailNotificationDigest.create(_notifications);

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

  /// Tóm tắt bằng model trên máy. Nếu model lỗi hoặc không có nội dung,
  /// hiển thị bản tóm tắt không cần model.
  Future<void> _summarize() async {
    final items = _digest.notifications;
    setState(() {
      _summarizing = true;
      _summary = '';
    });
    try {
      await for (final token in LocalAssistantLlm.reply(
        EmailSummarizer.promptFor(items),
        instruction: LocalAssistantLlm.emailInstruction,
      )) {
        if (!mounted) {
          return;
        }
        setState(() => _summary += token);
      }
      if (mounted && _summary.trim().isEmpty) {
        setState(() => _summary = EmailSummarizer.plainSummary(items));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _summary = EmailSummarizer.plainSummary(items));
      }
    } finally {
      if (mounted) {
        setState(() => _summarizing = false);
      }
    }
  }

  Future<void> _openAccessSettings() async {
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
        title: const Text('Xóa dữ liệu thông báo Gmail?'),
        content: const Text(
          'Các thông báo Gmail đã lưu trên thiết bị này sẽ bị xóa. '
          'Quyền Notification access không bị thay đổi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa dữ liệu'),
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

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} · $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final digest = _digest;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.mark_email_unread_outlined),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Gmail trên điện thoại',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (_hasAccess && _notifications.isNotEmpty)
                  IconButton(
                    tooltip: 'Xóa thông báo đã lưu',
                    onPressed: _clearLocalData,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                IconButton(
                  tooltip: 'Cập nhật thông báo',
                  onPressed: _isLoading ? null : _refresh,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            if (!_isAndroid)
              const Text('Đọc thông báo Gmail chỉ được hỗ trợ trên Android.')
            else if (!_hasAccess && !_isLoading) ...[
              const Text(
                'Bật Notification access để lưu title và nội dung xem trước '
                'của thông báo Gmail trên thiết bị này.',
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: _openAccessSettings,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Mở cài đặt quyền'),
                ),
              ),
            ] else if (_hasAccess) ...[
              Text(
                '${digest.count} thông báo Gmail trong 7 ngày gần nhất',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'Tổng hợp từ thông tin xem trước Gmail cung cấp. '
                'Dữ liệu chỉ lưu trên thiết bị.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              if (digest.highlights.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Chưa có thông báo Gmail trong khoảng thời gian này. '
                    'Hãy bật xem trước nội dung trong Gmail nếu muốn thấy snippets.',
                  ),
                )
              else ...[
                const Divider(height: 20),
                for (final item in digest.highlights)
                  _GmailNotificationTile(
                    notification: item,
                    dateLabel: _formatDate(item.receivedAt),
                  ),
              ],
            ],
            if (_hasAccess && _notifications.isNotEmpty) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: _summarizing ? null : _summarize,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(
                  _summarizing ? 'Đang tóm tắt...' : 'Tóm tắt bằng trợ lý trên máy',
                ),
              ),
              if (_summary.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_summary, style: const TextStyle(height: 1.4)),
                ),
            ],
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(),
              ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.red.shade700),
                ),
              ),
            if (_isAndroid)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Android cấp quyền đọc thông báo ở mức hệ thống. '
                  'Ứng dụng chỉ lưu thông báo từ Gmail, tối đa 30 ngày, '
                  'và không gửi chúng lên máy chủ.',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GmailNotificationTile extends StatelessWidget {
  const _GmailNotificationTile({
    required this.notification,
    required this.dateLabel,
  });

  final GmailNotification notification;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      title: Text(
        notification.title.isEmpty ? '(Không có tiêu đề)' : notification.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(dateLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            notification.body.isEmpty
                ? 'Gmail không cung cấp nội dung xem trước cho thông báo này.'
                : notification.body,
          ),
        ),
      ],
    );
  }
}
