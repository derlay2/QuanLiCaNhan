import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:quan_ly_ca_nhan/ai/sentence_model.dart';

/// Mọi test chạy với mô hình hiểu câu đã nạp, giống app thật.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  SentenceModel.instance = SentenceModel.fromBytes(
    ByteData.sublistView(File(SentenceModel.asset).readAsBytesSync()),
  );
  await testMain();
}
