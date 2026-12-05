import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:quan_ly_ca_nhan/database/secure_boxes.dart';

import 'test_helpers.dart';

void main() {
  late Directory dir;

  setUp(() async {
    useMemoryKeyStore();
    dir = Directory.systemTemp.createTempSync('secure_boxes_test_');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  test(
    'du lieu ghi vao box ma hoa khong xuat hien dang plaintext tren dia',
    () async {
      const secret = 'so-tien-bi-mat-123456';
      final box = await SecureBoxes.open<dynamic>('vault');
      await box.put('k', secret);
      await box.flush();
      await Hive.close();

      final files = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.contains('vault'));
      expect(files, isNotEmpty);
      for (final file in files) {
        expect(
          String.fromCharCodes(file.readAsBytesSync()),
          isNot(contains(secret)),
        );
      }
    },
  );

  test('box plaintext cu duoc chuyen sang ma hoa va file cu bi xoa', () async {
    final legacy = await Hive.openBox<dynamic>('old_notes');
    await legacy.put('a', 'ghi chu cu');
    await legacy.put('b', 'ghi chu cu hai');
    await legacy.close();
    expect(await Hive.boxExists('old_notes'), isTrue);

    final migrated = await SecureBoxes.open<dynamic>('old_notes');

    expect(migrated.get('a'), 'ghi chu cu');
    expect(migrated.get('b'), 'ghi chu cu hai');
    expect(await Hive.boxExists('old_notes'), isFalse);
  });

  test('mo lai box da ma hoa van doc duoc du lieu', () async {
    final box = await SecureBoxes.open<dynamic>('again');
    await box.put('x', 42);
    await box.close();

    final reopened = await SecureBoxes.open<dynamic>('again');
    expect(reopened.get('x'), 42);
  });
}
