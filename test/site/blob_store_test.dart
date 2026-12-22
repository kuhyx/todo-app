import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:todo/site/blob_store.dart';

void main() {
  final revoked = <String>[];
  setUp(revoked.clear);

  Future<BlobStore> open(IdbFactory factory) => BlobStore.open(
    factory,
    database: 'files-test',
    makeUrl: (bytes, mime) => 'blob:$mime/${bytes.length}',
    revokeUrl: revoked.add,
  );

  Uint8List bytes(int length) => Uint8List(length);

  test('a file survives a reopen, typed by its extension', () async {
    final factory = newIdbFactoryMemory();
    await (await open(factory)).put('a/b.PNG', bytes(3));

    final again = await open(factory);
    expect(again.keys, ['a/b.PNG']);
    expect(again.urlOf('a/b.PNG'), 'blob:image/png/3');
    expect(again.sizeOf('a/b.PNG'), 3);
    expect(again.urlOf('none'), isNull);
    expect(again.sizeOf('none'), isNull);
  });

  test('overwriting and deleting free the old URL', () async {
    final factory = newIdbFactoryMemory();
    final store = await open(factory);
    await store.put('x', bytes(1));
    await store.put('x', bytes(2));
    expect(revoked, ['blob:application/octet-stream/1']);

    await store.delete(['x', 'unknown']);
    expect(revoked, hasLength(2));
    expect((await open(factory)).keys, isEmpty);
  });
}
