import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../utils/app_log.dart';

/// Nguồn khoá mã hoá của Hive. Khoá phải nằm ngoài file dữ liệu.
abstract class HiveKeyStore {
  Future<List<int>> readOrCreateKey();
}

/// Lưu khoá trong kho bảo mật của hệ điều hành (Keystore trên Android).
/// Nếu kho này lỗi, ứng dụng không mở dữ liệu thay vì âm thầm ghi plaintext.
class SecureHiveKeyStore implements HiveKeyStore {
  const SecureHiveKeyStore();

  static const _keyName = 'hive_box_key_v1';
  static const _storage = FlutterSecureStorage();

  @override
  Future<List<int>> readOrCreateKey() async {
    final stored = await _storage.read(key: _keyName);
    if (stored != null) {
      return base64Decode(stored);
    }
    final key = Hive.generateSecureKey();
    await _storage.write(key: _keyName, value: base64Encode(key));
    return key;
  }
}

/// Mở các box Hive ở dạng mã hoá AES-256.
///
/// Box mã hoá dùng tên `<tên>_enc`. Nếu còn box plaintext cũ mang tên `<tên>`,
/// dữ liệu của nó được chuyển sang box mã hoá rồi xoá file plaintext, nên
/// dữ liệu không bao giờ nằm song song ở dạng không mã hoá sau lần mở đầu tiên.
class SecureBoxes {
  SecureBoxes._();

  /// Có thể thay trong test để không gọi kho bảo mật của hệ điều hành.
  static HiveKeyStore keyStore = const SecureHiveKeyStore();

  static HiveAesCipher? _cipher;

  static String encryptedName(String name) => '${name}_enc';

  static bool isOpen(String name) => Hive.isBoxOpen(encryptedName(name));

  static Box<T> box<T>(String name) => Hive.box<T>(encryptedName(name));

  /// Mở box [name] đã mã hoá. Gọi lại với box đang mở sẽ trả về chính box đó.
  static Future<Box<T>> open<T>(String name) async {
    final secureName = encryptedName(name);
    if (Hive.isBoxOpen(secureName)) {
      return Hive.box<T>(secureName);
    }
    _cipher ??= HiveAesCipher(await keyStore.readOrCreateKey());
    final box = await Hive.openBox<T>(secureName, encryptionCipher: _cipher);
    if (await Hive.boxExists(name)) {
      await _migratePlaintext<T>(name, box);
    }
    return box;
  }

  /// Dùng cho test: xoá khoá đã cache để lần mở sau đọc lại từ [keyStore].
  static void resetForTest() {
    _cipher = null;
  }

  static Future<void> _migratePlaintext<T>(String name, Box<T> target) async {
    try {
      final legacy = Hive.isBoxOpen(name)
          ? Hive.box<T>(name)
          : await Hive.openBox<T>(name);
      for (final key in legacy.keys.toList()) {
        if (!target.containsKey(key)) {
          await target.put(key, legacy.get(key) as T);
        }
      }
      await legacy.close();
      await Hive.deleteBoxFromDisk(name);
    } catch (error, stackTrace) {
      // Không xoá file plaintext nếu chưa chắc đã chuyển xong hết dữ liệu.
      AppLog.error('SecureBoxes.migrate($name)', error, stackTrace);
      rethrow;
    }
  }
}
