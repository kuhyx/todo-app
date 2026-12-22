/// Only the public browser build keeps attachments in the browser.
library;

import 'package:todo/attachments/image_store_browser.dart';

/// Unreachable off the web.
Future<BrowserImageStore> openBrowserImageStore() =>
    throw UnsupportedError('the browser store is web-only');
