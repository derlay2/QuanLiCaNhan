import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/utils/new_id.dart';

void main() {
  test('tạo liên tiếp vẫn không trùng và luôn tăng', () {
    final ids = [for (var i = 0; i < 10000; i++) newId()];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, orderedEquals([...ids]..sort()));
  });
}
