import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:quan_ly_ca_nhan/services/settings_service.dart';

import 'test_helpers.dart';

void main() {
  late Directory dir;

  setUp(() async {
    useMemoryKeyStore();
    dir = Directory.systemTemp.createTempSync('app_lock_test_');
    Hive.init(dir.path);
    await SettingsService.init();
  });

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  test('khoa ung dung mac dinh la tat', () {
    expect(SettingsService.appLockEnabled, isFalse);
  });

  test('bat va tat khoa ung dung duoc luu lai', () async {
    await SettingsService.setAppLockEnabled(true);
    expect(SettingsService.appLockEnabled, isTrue);

    await SettingsService.setAppLockEnabled(false);
    expect(SettingsService.appLockEnabled, isFalse);
  });
}
