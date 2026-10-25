import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/email_monitor_service.dart';

class EmailSummaryPanel extends StatefulWidget {
  const EmailSummaryPanel({super.key});

  @override
  State<EmailSummaryPanel> createState() => _EmailSummaryPanelState();
}

class _EmailSummaryPanelState extends State<EmailSummaryPanel> {
  EmailMonitorStatus? _status;
  SummaryRequestStatus? _requestStatus;
  List<EmailSummary> _summaries = [];
  String? _error;
  bool _isLoading = false;
  bool _isConnecting = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    if (EmailMonitorService.isConfigured &&
        FirebaseAuth.instance.currentUser != null) {
      _refresh();
      _scheduleRefresh();
    }
  }

  void _scheduleRefresh({bool confirmationPending = false}) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      Duration(seconds: confirmationPending ? 10 : 60),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!EmailMonitorService.isConfigured ||
        FirebaseAuth.instance.currentUser == null) {
      return;
    }
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final results = await Future.wait([
        EmailMonitorService.status(),
        EmailMonitorService.summaries(),
        EmailMonitorService.summaryRequestStatus(),
      ]);
      if (!mounted) {
        return;
      }
      setState(() {
        _status = results[0] as EmailMonitorStatus;
        _summaries = results[1] as List<EmailSummary>;
        _requestStatus = results[2] as SummaryRequestStatus;
        _error = null;
        _isLoading = false;
      });
      _scheduleRefresh(
        confirmationPending:
            _requestStatus?.status == 'pending' ||
            _requestStatus?.status == 'processing',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _requestSummary() async {
    if (_isConnecting ||
        _requestStatus?.status == 'pending' ||
        _requestStatus?.status == 'processing') {
      return;
    }
    setState(() => _isConnecting = true);
    try {
      final status = await EmailMonitorService.requestSevenDaySummary();
      if (!mounted) {
        return;
      }
      setState(() {
        _requestStatus = status;
        _error = null;
      });
      _scheduleRefresh(confirmationPending: true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã gửi email xác nhận tới ${_status?.emailAddress ?? 'Gmail đã kết nối'}.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  Future<void> _connect() async {
    if (_isConnecting) {
      return;
    }
    setState(() => _isConnecting = true);
    try {
      final authorizationUrl = await EmailMonitorService.beginConnection();
      final opened = await launchUrl(
        authorizationUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw StateError('Không mở được trang cấp quyền Gmail.');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cấp quyền Gmail trong trình duyệt, sau đó quay lại app.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ngắt kết nối Gmail?'),
        content: const Text(
          'App sẽ xóa token và các bản tóm tắt đã lưu trên backend.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Giữ kết nối'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ngắt kết nối'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    try {
      await EmailMonitorService.disconnect();
      if (mounted) {
        setState(() {
          _status = null;
          _requestStatus = null;
          _summaries = [];
        });
      }
      await _refresh();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) {
      return '';
    }
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} · $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final userIsSignedIn = FirebaseAuth.instance.currentUser != null;
    final configured = EmailMonitorService.isConfigured;
    final connected = _status?.connected ?? false;
    final backendReady = _status?.configured ?? true;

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
                    'Tóm tắt Gmail',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (connected)
                  IconButton(
                    tooltip: 'Ngắt Gmail',
                    onPressed: _disconnect,
                    icon: const Icon(Icons.link_off_rounded),
                  ),
                IconButton(
                  tooltip: 'Làm mới tóm tắt',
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
            if (!configured) const Text('Chưa cấu hình địa chỉ backend email.'),
            if (configured && !userIsSignedIn)
              const Text('Đăng nhập để kết nối Gmail riêng cho tài khoản này.'),
            if (configured &&
                userIsSignedIn &&
                _status != null &&
                !backendReady)
              const Text('Backend chưa cấu hình Google OAuth cho Gmail.'),
            if (configured && userIsSignedIn && backendReady && !connected) ...[
              const Text('Chưa kết nối hộp thư Gmail.'),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: _isConnecting ? null : _connect,
                  icon: _isConnecting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.mail_outline_rounded),
                  label: const Text('Kết nối Gmail'),
                ),
              ),
            ],
            if (connected) ...[
              Text(
                'Đã kết nối ${_status?.emailAddress ?? 'Gmail'}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              const SizedBox(height: 8),
              if (_requestStatus?.status == 'pending')
                Text(
                  'Đang chờ xác nhận qua email. Liên kết hết hạn '
                  '${_formatDate(_requestStatus?.expiresAt)}.',
                )
              else if (_requestStatus?.status == 'processing')
                const Text('Đã xác nhận · đang lấy và tóm tắt email...')
              else if (_requestStatus?.status == 'completed')
                Text(
                  'Đã xác nhận · ${_requestStatus!.summaryCount} email trong 7 ngày.',
                )
              else if (_requestStatus?.status == 'expired')
                const Text('Liên kết xác nhận đã hết hạn. Hãy gửi yêu cầu mới.')
              else if (_requestStatus?.status == 'failed' ||
                  _requestStatus?.status == 'send_failed')
                const Text(
                  'Không hoàn tất được yêu cầu. Kiểm tra cấu hình rồi thử lại.',
                ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed:
                    _isConnecting ||
                        _requestStatus?.status == 'pending' ||
                        _requestStatus?.status == 'processing'
                    ? null
                    : _requestSummary,
                icon: _isConnecting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.summarize_outlined),
                label: const Text('Tóm tắt 7 ngày'),
              ),
              if (_summaries.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text('Chưa có bản tóm tắt được xác nhận.'),
                )
              else ...[
                const Divider(height: 20),
                for (final summary in _summaries.take(5))
                  _EmailSummaryTile(
                    summary: summary,
                    dateLabel: _formatDate(summary.receivedAt),
                  ),
              ],
            ],
            if (_status?.lastError case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Lỗi theo dõi email: $error',
                  style: TextStyle(color: Colors.red.shade700),
                ),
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
          ],
        ),
      ),
    );
  }
}

class _EmailSummaryTile extends StatelessWidget {
  const _EmailSummaryTile({required this.summary, required this.dateLabel});

  final EmailSummary summary;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.only(bottom: 12),
      title: Text(
        summary.subject,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [
          summary.sender,
          dateLabel,
        ].where((value) => value.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        Align(alignment: Alignment.centerLeft, child: Text(summary.summary)),
      ],
    );
  }
}
