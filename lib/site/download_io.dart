/// Only the public browser build downloads; nothing else calls these.
library;

/// Unreachable off the web.
void downloadUrl(String url, String name) =>
    throw UnsupportedError('downloads are browser-only');

/// Unreachable off the web.
void downloadText(
  String name,
  String text, {
  String mimeType = 'text/plain;charset=utf-8',
}) => throw UnsupportedError('downloads are browser-only');
