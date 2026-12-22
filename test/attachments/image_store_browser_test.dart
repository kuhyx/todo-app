import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:todo/attachments/image_store_api.dart';
import 'package:todo/attachments/image_store_browser.dart';
import 'package:todo/site/blob_store.dart';

void main() {
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2]);

  Future<BrowserImageStore> open(
    IdbFactory factory, {
    List<String>? revoked,
    PrepareImage? prepare,
  }) async => BrowserImageStore(
    await BlobStore.open(
      factory,
      database: BrowserImageStore.databaseName,
      makeUrl: (bytes, mime) => 'blob:$mime/${bytes.length}',
      revokeUrl: (url) => revoked?.add(url),
    ),
    prepare: prepare ?? (bytes) async => Uint8List.fromList([1, 2, 3]),
  );

  test('a picture is re-encoded and survives a reopen', () async {
    final factory = newIdbFactoryMemory();
    final store = await open(factory);
    final ref = (await store.attach('n1', jpeg))!;

    final again = await open(factory);
    final source = again.sourceFor(ref) as NetworkImageSource;
    expect(source.url, 'blob:image/jpeg/3');
    expect(await again.sizeOf(ref), 3);
  });

  test('other files are kept byte for byte', () async {
    final store = await open(newIdbFactoryMemory());
    final data = Uint8List.fromList(utf8.encode('hello'));
    expect(await store.attach('n1', data), isNull);

    final attachment = await store.attachFile(
      'n1',
      XFile.fromData(data, path: 'a.txt', name: 'a.txt'),
    );
    expect(attachment.isImage, isFalse);
    expect(await store.sizeOf(attachment.ref), 5);
  });

  test('a picture that cannot be decoded stays a file', () async {
    final store = await open(newIdbFactoryMemory(), prepare: (_) async => null);
    expect(await store.attach('n1', jpeg), isNull);
  });

  test('pruning drops only what no note links', () async {
    final factory = newIdbFactoryMemory();
    final revoked = <String>[];
    final store = await open(factory, revoked: revoked);
    final kept = (await store.attach('n1', jpeg))!;
    final gone = (await store.attach('n1', jpeg))!;

    await store.prune(['![](${kept.url})']);

    expect(revoked, hasLength(1));
    final again = await open(factory);
    expect(again.sourceFor(kept), isA<NetworkImageSource>());
    expect(again.sourceFor(gone), isA<MissingImageSource>());
  });
}
