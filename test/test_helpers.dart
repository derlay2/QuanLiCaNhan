import 'package:quan_ly_ca_nhan/database/secure_boxes.dart';

/// Khoá giả trong bộ nhớ để test không gọi kho bảo mật của hệ điều hành.
class MemoryKeyStore implements HiveKeyStore {
  MemoryKeyStore(this._key);

  final List<int> _key;

  @override
  Future<List<int>> readOrCreateKey() async => _key;
}

/// Gọi trước mỗi test cần Hive: dùng khoá cố định và xoá cipher đã cache.
void useMemoryKeyStore() {
  SecureBoxes.keyStore = MemoryKeyStore(List<int>.generate(32, (i) => i));
  SecureBoxes.resetForTest();
}
