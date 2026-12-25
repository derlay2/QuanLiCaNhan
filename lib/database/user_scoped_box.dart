import 'package:hive_flutter/hive_flutter.dart';

import 'secure_boxes.dart';

/// Box mã hóa tách riêng cho từng tài khoản trên cùng một máy.
class UserScopedBox {
  UserScopedBox(this.prefix);

  static const _legacyCheckedKey = '_legacy_checked';

  final String prefix;
  String? _openName;

  /// `null` khi chưa gọi [switchUser].
  Box<dynamic>? get box {
    final name = _openName;
    return name != null && SecureBoxes.isOpen(name)
        ? SecureBoxes.box<dynamic>(name)
        : null;
  }

  /// Mở box của [userId]. Dữ liệu khách nhập trước khi đăng nhập được gộp vào
  /// tài khoản, giống công việc và thu chi.
  ///
  /// [legacy] là box dùng chung của phiên bản cũ. Chỉ người đang dùng app ở lần
  /// mở đầu tiên sau khi cập nhật mới được nhận dữ liệu đó. Nếu lúc ấy không ai
  /// đăng nhập thì không biết chủ của nó là ai, nên để yên và không hiện ra.
  Future<void> switchUser(
    String? userId, {
    Box<dynamic>? legacy,
    Iterable<dynamic>? legacyKeys,
    bool canClaimLegacy = false,
  }) async {
    final name = '${prefix}_${userId ?? 'guest'}';
    final current = box;
    if (current == null || _openName != name) {
      await current?.close();
      await SecureBoxes.open<dynamic>(name);
      _openName = name;
    }
    final target = box!;

    final checkedKey = '$_legacyCheckedKey:$prefix';
    if (legacy != null && !legacy.containsKey(checkedKey)) {
      if (canClaimLegacy) {
        final keys = (legacyKeys ?? legacy.keys).toList();
        await _move(legacy, target, keys);
      }
      await legacy.put(checkedKey, true);
    }

    if (userId != null) {
      final guest = await SecureBoxes.open<dynamic>('${prefix}_guest');
      await _move(guest, target, guest.keys.toList());
      await guest.close();
    }
  }

  static Future<void> _move(
    Box<dynamic> from,
    Box<dynamic> to,
    List<dynamic> keys,
  ) async {
    for (final key in keys) {
      if (from.containsKey(key) && !to.containsKey(key)) {
        await to.put(key, from.get(key));
      }
      await from.delete(key);
    }
  }
}
