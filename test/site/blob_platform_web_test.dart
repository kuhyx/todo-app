// Runs in a real browser only: flutter test --platform chrome <this file>
@TestOn('browser')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo/site/blob_platform_web.dart';

void main() {
  // A 4x2 transparent PNG.
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAQAAAACCAYAAAB/qH1jAAAAC0lEQVR4nGNgIAQA'
    'ACIAAV64IdsAAAAASUVORK5CYII=',
  );

  test('a picture becomes a JPEG, junk does not', () async {
    final jpeg = await encodeJpeg(png, maxSide: 2, quality: 80);
    expect(jpeg!.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
    expect(await encodeJpeg(utf8.encode('no'), maxSide: 2, quality: 80), null);
  });

  test('stores in IndexedDB and hands out object URLs', () async {
    final name = 'blob-test-${DateTime.now().microsecondsSinceEpoch}';
    await (await openBrowserBlobStore(name)).put('a.png', png);
    final again = await openBrowserBlobStore(name);
    expect(again.urlOf('a.png'), startsWith('blob:'));
    expect(again.sizeOf('a.png'), png.length);
    await again.delete(['a.png']);
  });
}
