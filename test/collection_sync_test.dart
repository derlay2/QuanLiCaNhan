import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/services/collection_sync.dart';

/// Bản ghi tối giản để kiểm thử máy đồng bộ, không cần Hive hay Firebase.
class _Item {
  _Item(this.id, this.text, this.updatedAt, {this.localFile, this.remoteFile});

  final String id;
  final String text;
  final int updatedAt;
  final String? localFile;
  final String? remoteFile;
}

/// Máy chủ giả, áp cùng luật với `firestore.rules`: từ chối bản cũ hơn và bản
/// có mốc quá xa trong tương lai.
class _Server implements RemoteCollection {
  final docs = <String, RemoteData>{};
  final log = <String>[];
  final _watchers = <StreamController<RemoteSnapshot>>[];
  int now = 1000;
  bool denyAll = false;

  @override
  Stream<RemoteSnapshot> watch(String userId) {
    late final StreamController<RemoteSnapshot> controller;
    controller = StreamController(
      onListen: () => controller.add(
        RemoteSnapshot(changes: Map.of(docs), docs: Map.of(docs)),
      ),
    );
    _watchers.add(controller);
    return controller.stream;
  }

  @override
  Future<void> set(String userId, String id, RemoteData data) async {
    final stored = docs[id]?['updatedAt'] as int? ?? 0;
    final incoming = data['updatedAt'] as int;
    if (denyAll || incoming < stored || incoming > now + 300) {
      log.add('deny $id');
      throw const RemoteWriteDenied('rules');
    }
    docs[id] = data;
    log.add(data['deleted'] == true ? 'tombstone $id' : 'set $id');
    for (final watcher in _watchers) {
      watcher.add(RemoteSnapshot(changes: {id: data}, docs: Map.of(docs)));
    }
  }

  @override
  Future<RemoteData?> get(String userId, String id) async => docs[id];
}

class _Device {
  _Device(this.server) {
    sync = CollectionSync<_Item>(
      name: 'test',
      remote: server,
      currentUserId: () => userId,
      allLocal: () => items.values.toList(),
      getLocal: (id) => items[id],
      idOf: (item) => item.id,
      updatedAtOf: (item) => _date(item.updatedAt),
      toMap: (item) => {
        'text': item.text,
        'updatedAt': item.updatedAt,
        'file': item.remoteFile,
        'deleted': false,
      },
      fromMap: (id, data) => _Item(
        id,
        data['text'] as String,
        data['updatedAt'] as int,
        remoteFile: data['file'] as String?,
      ),
      dateFrom: (value) => value is int ? _date(value) : null,
      restampLocal: (id, at) async =>
          items[id] = _Item(id, items[id]!.text, at.millisecondsSinceEpoch),
      putFromRemote: (item) async => items[item.id] = item,
      deleteFromRemote: (id) async => items.remove(id),
      notifyChanged: () {},
      onStatusChanged: () {},
      hasPendingFiles: (item) =>
          item.localFile != null && item.remoteFile == null,
      uploadFiles: (id, uid) async {
        server.log.add('upload $id');
        final error = uploadError;
        final item = items[id]!;
        if (error != null) {
          return FileUploadResult(error: error);
        }
        return FileUploadResult(
          updated: items[id] = _Item(
            id,
            item.text,
            item.updatedAt + 1,
            localFile: item.localFile,
            remoteFile: 'cloud/$id',
          ),
        );
      },
      deleteFile: (path) async => server.log.add('delete-file $path'),
    );
  }

  final _Server server;
  final items = <String, _Item>{};
  late final CollectionSync<_Item> sync;
  String? userId;
  Object? uploadError;

  static DateTime _date(int value) =>
      DateTime.fromMillisecondsSinceEpoch(value);

  void signIn() {
    userId = 'u1';
    sync.start('u1');
  }

  Future<void> save(_Item item) {
    items[item.id] = item;
    return sync.push(item);
  }

  Future<void> delete(String id, int at) {
    final file = items.remove(id)?.remoteFile;
    return sync.pushDeletion(id, deletedAt: _date(at), filePaths: [?file]);
  }
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late _Server server;
  late _Device phone;
  late _Device tablet;

  setUp(() async {
    server = _Server();
    phone = _Device(server)..signIn();
    tablet = _Device(server)..signIn();
    await _settle();
  });

  test('sua o may nay hien o may kia', () async {
    await phone.save(_Item('a', 'Họp', 100));
    await _settle();
    expect(tablet.items['a']?.text, 'Họp');
    expect(phone.sync.status, SyncStatus.synced);
  });

  test(
    'ban cu gui muon bi bo va may nhan lai ban moi, khong bao loi',
    () async {
      server.docs['a'] = {'text': 'Mới', 'updatedAt': 200, 'deleted': false};
      await phone.save(_Item('a', 'Cũ', 150));
      await _settle();

      expect(server.docs['a']!['text'], 'Mới');
      expect(phone.items['a']!.text, 'Mới');
      expect(phone.sync.status, SyncStatus.synced);
    },
  );

  test('bi tu choi ma may chu khong co ban moi hon thi phai bao loi', () async {
    server.denyAll = true;
    await phone.save(_Item('a', 'Họp', 100));
    await _settle();

    expect(phone.sync.status, SyncStatus.error);
    expect(phone.sync.lastError, contains('từ chối'));
    expect(phone.items['a'], isNotNull, reason: 'Dữ liệu trên máy vẫn còn');
  });

  test('dong ho chay nhanh bi chan, khong khoa ban ghi cua may khac', () async {
    await phone.save(_Item('a', 'Từ tương lai', server.now + 100000));
    await _settle();
    expect(server.docs, isEmpty);
    expect(phone.sync.status, SyncStatus.error);

    await tablet.save(_Item('a', 'Đúng giờ', 900));
    expect(server.docs['a']!['text'], 'Đúng giờ');
  });

  test('loi cua mot ban ghi khong bi thay doi khac che mat', () async {
    phone.uploadError = 'Tệp quá lớn';
    await phone.save(_Item('a', 'Có tệp', 100, localFile: 'big.zip'));
    await tablet.save(_Item('b', 'Việc khác', 110));
    await _settle();

    expect(phone.items['b'], isNotNull);
    expect(phone.sync.status, SyncStatus.error);
  });

  test('gui ban ghi truoc, tep sau; tep loi khong giu ban ghi lai', () async {
    phone.uploadError = 'Tệp quá lớn';
    await phone.save(_Item('a', 'Có tệp', 100, localFile: 'big.zip'));
    expect(server.log.take(2), ['set a', 'upload a']);
    expect(server.docs['a']!['text'], 'Có tệp');

    phone.uploadError = null;
    await phone.save(_Item('a', 'Có tệp', 120, localFile: 'ok.zip'));
    await _settle();
    expect(server.docs['a']!['file'], 'cloud/a');
    expect(tablet.items['a']!.remoteFile, 'cloud/a');
    expect(phone.sync.status, SyncStatus.synced);
  });

  test('xoa: ghi dau xoa truoc roi moi xoa tep', () async {
    await phone.save(_Item('a', 'x', 100, remoteFile: 'cloud/a'));
    await _settle();
    server.log.clear();
    await phone.delete('a', 200);
    await _settle();

    expect(server.log, ['tombstone a', 'delete-file cloud/a']);
    expect(tablet.items, isEmpty);
  });

  test('lenh xoa bi tu choi thi tep con nguyen va ban moi quay lai', () async {
    await phone.save(_Item('a', 'x', 100, remoteFile: 'cloud/a'));
    await _settle();
    server.docs['a'] = {
      'text': 'Sửa ở máy khác',
      'updatedAt': 500,
      'file': 'cloud/a',
      'deleted': false,
    };
    server.log.clear();
    await phone.delete('a', 200);

    expect(server.log, ['deny a']);
    expect(phone.items['a']!.text, 'Sửa ở máy khác');
  });

  test('hoan tac ngay sau khi xoa thi tep duoc giu hoac tai lai', () async {
    await phone.save(
      _Item('a', 'x', 100, localFile: 'a.png', remoteFile: 'cloud/a'),
    );
    await _settle();
    final deleting = phone.delete('a', 200);
    final restoring = phone.save(_Item('a', 'x', 300, localFile: 'a.png'));
    await Future.wait([deleting, restoring]);
    await _settle();

    expect(server.docs['a']!['deleted'], isFalse);
    expect(server.docs['a']!['file'], 'cloud/a');
    expect(server.log.last, isNot(startsWith('delete-file')));
    expect(tablet.items['a'], isNotNull);
  });

  test('viec tao khi mat mang duoc gui len khi dang nhap lai', () async {
    final offline = _Device(server)..items['z'] = _Item('z', 'Ngoại tuyến', 50);
    offline.signIn();
    await _settle();
    expect(server.docs['z']!['text'], 'Ngoại tuyến');
    expect(phone.items['z'], isNotNull);
  });

  test('ban ghi mang moc tuong lai xa duoc ban dung gio thay the', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final poisoned = now + const Duration(days: 400).inMilliseconds;
    server
      ..now = now
      ..docs['a'] = {
        'text': 'Sai giờ',
        'updatedAt': poisoned,
        'deleted': false,
      };
    final laptop = _Device(server)
      ..items['a'] = _Item('a', 'Sai giờ', poisoned)
      ..signIn();
    await _settle();
    server.docs.remove('a');
    await phone.save(_Item('a', 'Đúng giờ', now));
    await _settle();
    expect(laptop.items['a']!.text, 'Đúng giờ');
  });

  test('chinh lai gio dung thi ban bi tu choi tu len duoc', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final ahead = now + const Duration(hours: 3).inMilliseconds;
    server
      ..now = now
      ..docs['a'] = {'text': 'Cũ', 'updatedAt': now - 60000, 'deleted': false};

    // Bản ghi mang mốc nhanh 3 giờ, còn giờ máy nay đã đúng.
    await phone.save(_Item('a', 'Sửa lúc giờ sai', ahead));
    expect(server.docs['a']!['text'], 'Sửa lúc giờ sai');
    expect(server.docs['a']!['updatedAt'], lessThan(ahead));
    expect(phone.items['a']!.updatedAt, server.docs['a']!['updatedAt']);
    await _settle();
    expect(phone.sync.status, SyncStatus.synced);

    // Lệnh xóa cũng vậy.
    await phone.delete('a', ahead);
    expect(server.docs['a']!['deleted'], isTrue);
  });

  test('mo lai app thi gui lai ban va lenh xoa tung that bai', () async {
    await phone.save(_Item('b', 'Sẽ xóa', 100));
    server.denyAll = true;
    await phone.save(_Item('a', 'Họp', 100));
    await phone.delete('b', 200);
    expect(phone.sync.status, SyncStatus.error);

    server.denyAll = false;
    await phone.sync.retryFailed();
    await _settle();
    expect(server.docs['a']!['text'], 'Họp');
    expect(server.docs['b']!['deleted'], isTrue);
    expect(phone.sync.status, SyncStatus.synced);
  });
}
