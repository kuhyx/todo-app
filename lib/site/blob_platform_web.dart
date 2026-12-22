/// The browser pieces behind `BlobStore`: object URLs, and photo re-encoding
/// on a canvas. Knows nothing about the app.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:idb_shim/idb_browser.dart';
import 'package:todo/site/blob_store.dart';
import 'package:web/web.dart' as web;

/// Opens [database] in this browser's IndexedDB.
Future<BlobStore> openBrowserBlobStore(String database) => BlobStore.open(
  idbFactoryBrowser,
  database: database,
  makeUrl: (bytes, mimeType) => web.URL.createObjectURL(
    web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType)),
  ),
  // A JS interop member cannot be torn off.
  // ignore: unnecessary_lambdas
  revokeUrl: (url) => web.URL.revokeObjectURL(url),
);

/// [bytes] as a JPEG of at most [maxSide] pixels a side, EXIF gone and
/// orientation applied; null when the browser cannot decode them.
///
/// A canvas, not a Dart decoder, which would freeze a phone for seconds.
Future<Uint8List?> encodeJpeg(
  Uint8List bytes, {
  required int maxSide,
  required int quality,
}) async {
  try {
    final bitmap = await web.window
        .createImageBitmap(web.Blob([bytes.toJS].toJS))
        .toDart;
    final scale = math.min(1, maxSide / math.max(bitmap.width, bitmap.height));
    final width = math.max(1, (bitmap.width * scale).round());
    final height = math.max(1, (bitmap.height * scale).round());
    final canvas = web.HTMLCanvasElement()
      ..width = width
      ..height = height;
    (canvas.getContext('2d')! as web.CanvasRenderingContext2D)
      // JPEG has no alpha: clear pixels would come out black.
      ..fillStyle = 'white'.toJS
      ..fillRect(0, 0, width, height)
      ..drawImage(bitmap, 0, 0, width, height);
    bitmap.close();
    final done = Completer<web.Blob?>();
    canvas.toBlob(
      // `toJS` needs a plain function, not a tear-off.
      // ignore: unnecessary_lambdas
      ((web.Blob? blob) => done.complete(blob)).toJS,
      'image/jpeg',
      (quality / 100).toJS,
    );
    final blob = await done.future;
    if (blob == null) return null;
    return (await blob.arrayBuffer().toDart).toDart.asUint8List();
  } on Object {
    return null;
  }
}
