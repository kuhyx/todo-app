/// Wires the attachment store of the public browser build to the browser.
library;

import 'package:todo/attachments/image_store_browser.dart';
import 'package:todo/images/image_processing.dart'
    show kJpegQuality, kMaxImageSide;
import 'package:todo/site/blob_platform_web.dart';

/// Opens the attachment store of this browser.
Future<BrowserImageStore> openBrowserImageStore() async => BrowserImageStore(
  await openBrowserBlobStore(BrowserImageStore.databaseName),
  prepare: (bytes) =>
      encodeJpeg(bytes, maxSide: kMaxImageSide, quality: kJpegQuality),
);
