import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/app_log.dart';
import '../utils/home_widget_snapshot.dart';

/// Cầu nối với widget màn hình chính trên Android.
///
/// Flutter ghi bản chụp dữ liệu (JSON) xuống phía native qua [_channel]; widget
/// đọc bản đó để vẽ. Khi người dùng bấm nút trên widget, native gửi tuyến
/// (`add` hoặc `home`) về đây qua [pendingRoute].
class HomeWidgetService {
  HomeWidgetService._();

  static const _channel = MethodChannel('quan_ly_ca_nhan/home_widget');

  /// Tuyến đang chờ xử lý: `add` mở màn hình thêm việc. `null` khi không có.
  static final ValueNotifier<String?> pendingRoute = ValueNotifier(null);

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  static bool _initialized = false;

  /// Gọi một lần khi khởi động để nhận các tuyến gửi từ widget.
  static void init() {
    if (_initialized || !_isAndroid) {
      return;
    }
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onRoute') {
        pendingRoute.value = call.arguments as String?;
      }
    });
  }

  /// Hàm dựng bản chụp từ dữ liệu hiện có. Được đặt một lần khi khởi động
  /// (xem `main.dart`), để các nơi ghi dữ liệu chỉ cần gọi [requestRefresh].
  static HomeWidgetSnapshot Function()? snapshotBuilder;

  /// Dựng lại bản chụp và yêu cầu widget vẽ lại. Lỗi bị bỏ qua vì widget chỉ là
  /// phần phụ, không được làm hỏng việc chính.
  static Future<void> requestRefresh() async {
    final build = snapshotBuilder;
    if (!_isAndroid || build == null) {
      return;
    }
    try {
      // Dựng snapshot cũng nằm trong try: khi gọi sớm (trước khi mở kho chi tiêu
      // của người dùng) việc đọc dữ liệu có thể lỗi, và lỗi đó không được làm sập app.
      final snapshot = build();
      await _channel.invokeMethod<void>(
        'updateSnapshot',
        jsonEncode(snapshot.toJson()),
      );
    } on PlatformException {
      // Widget chưa được thêm vào màn hình hoặc native chưa sẵn sàng.
    } on MissingPluginException {
      // Chạy trên môi trường test hoặc nền tảng không có native.
    } catch (error, stackTrace) {
      AppLog.error('HomeWidgetService.requestRefresh', error, stackTrace);
    }
  }

  /// Lấy tuyến mà app được mở lên từ widget (nếu có) rồi xóa nó.
  static Future<String?> takeLaunchRoute() async {
    if (!_isAndroid) {
      return null;
    }
    try {
      return await _channel.invokeMethod<String>('takeLaunchRoute');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
