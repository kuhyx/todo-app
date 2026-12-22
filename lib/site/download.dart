/// Saving a file to the visitor's device (public browser build only).
library;

export 'download_io.dart' if (dart.library.js_interop) 'download_web.dart';
