import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

@immutable
class EmailSummary {
  const EmailSummary({
    required this.id,
    required this.sender,
    required this.subject,
    required this.summary,
    this.receivedAt,
  });

  final String id;
  final String sender;
  final String subject;
  final String summary;
  final DateTime? receivedAt;

  factory EmailSummary.fromJson(Map<String, dynamic> json) => EmailSummary(
    id: json['id'] as String? ?? '',
    sender: json['sender'] as String? ?? 'Người gửi không rõ',
    subject: json['subject'] as String? ?? '(Không có tiêu đề)',
    summary: json['summary'] as String? ?? '',
    receivedAt: DateTime.tryParse(json['receivedAt'] as String? ?? ''),
  );
}

@immutable
class EmailMonitorStatus {
  const EmailMonitorStatus({
    required this.configured,
    required this.connected,
    required this.summaryCount,
    this.emailAddress,
    this.lastCheckedAt,
    this.lastError,
  });

  final bool configured;
  final bool connected;
  final int summaryCount;
  final String? emailAddress;
  final DateTime? lastCheckedAt;
  final String? lastError;

  factory EmailMonitorStatus.fromJson(Map<String, dynamic> json) =>
      EmailMonitorStatus(
        configured: json['configured'] as bool? ?? false,
        connected: json['connected'] as bool? ?? false,
        summaryCount: (json['summaryCount'] as num?)?.toInt() ?? 0,
        emailAddress: json['emailAddress'] as String?,
        lastCheckedAt: DateTime.tryParse(
          json['lastCheckedAt'] as String? ?? '',
        ),
        lastError: json['lastError'] as String?,
      );
}

@immutable
class SummaryRequestStatus {
  const SummaryRequestStatus({
    required this.status,
    required this.summaryCount,
    this.expiresAt,
  });

  final String status;
  final int summaryCount;
  final DateTime? expiresAt;

  factory SummaryRequestStatus.fromJson(Map<String, dynamic> json) {
    final expiresAt = (json['expiresAt'] as num?)?.toInt();
    return SummaryRequestStatus(
      status: json['status'] as String? ?? 'none',
      summaryCount: (json['summaryCount'] as num?)?.toInt() ?? 0,
      expiresAt: expiresAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000),
    );
  }
}

class EmailMonitorService {
  EmailMonitorService._();

  static const _baseUrl = String.fromEnvironment('EMAIL_API_BASE_URL');
  static bool get isConfigured => _baseUrl.trim().isNotEmpty;

  static Uri _uri(String path) =>
      Uri.parse('${_baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  static Future<Map<String, String>> _headers() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Hãy đăng nhập trước khi kết nối Gmail.');
    }
    final idToken = await user.getIdToken(true);
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Không lấy được thông tin đăng nhập.');
    }
    return {'Authorization': 'Bearer $idToken', 'Accept': 'application/json'};
  }

  static Future<EmailMonitorStatus> status() async {
    final response = await http.get(
      _uri('/email/status'),
      headers: await _headers(),
    );
    _ensureSuccess(response);
    return EmailMonitorStatus.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  static Future<List<EmailSummary>> summaries() async {
    final response = await http.get(
      _uri('/email/summaries?limit=30'),
      headers: await _headers(),
    );
    _ensureSuccess(response);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return (body['items'] as List<dynamic>? ?? const [])
        .map((item) => EmailSummary.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  static Future<SummaryRequestStatus> summaryRequestStatus() async {
    final response = await http.get(
      _uri('/email/summary-request/status'),
      headers: await _headers(),
    );
    _ensureSuccess(response);
    return SummaryRequestStatus.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  static Future<SummaryRequestStatus> requestSevenDaySummary() async {
    final response = await http.post(
      _uri('/email/summaries/request'),
      headers: await _headers(),
    );
    _ensureSuccess(response);
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    return SummaryRequestStatus(
      status: 'pending',
      summaryCount: 0,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        ((result['expiresAt'] as num).toInt()) * 1000,
      ),
    );
  }

  static Future<Uri> beginConnection() async {
    final response = await http.post(
      _uri('/email/connect'),
      headers: await _headers(),
    );
    _ensureSuccess(response);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final url = body['authorizationUrl'] as String?;
    if (url == null) {
      throw const FormatException('Backend không trả về URL OAuth.');
    }
    return Uri.parse(url);
  }

  static Future<void> disconnect() async {
    final response = await http.delete(
      _uri('/email/connection'),
      headers: await _headers(),
    );
    _ensureSuccess(response);
  }

  static void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }
    throw HttpException(
      'Email API trả về ${response.statusCode}: ${response.body}',
    );
  }
}

class HttpException implements Exception {
  const HttpException(this.message);
  final String message;

  @override
  String toString() => message;
}
