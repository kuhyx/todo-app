/// `openBrowserImageStore()` for the current platform. The stub keeps
/// `image_store_web.dart` testable on the VM.
library;

export 'browser_platform_io.dart'
    if (dart.library.js_interop) 'browser_platform_web.dart';
