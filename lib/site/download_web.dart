import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Saves what [url] points at as [name].
void downloadUrl(String url, String name) {
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.append(anchor);
  anchor
    ..click()
    ..remove();
}

/// Saves [text] as the file [name].
void downloadText(
  String name,
  String text, {
  String mimeType = 'text/plain;charset=utf-8',
}) {
  final url = web.URL.createObjectURL(
    web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: mimeType)),
  );
  downloadUrl(url, name);
  // Not revoked at once: some browsers start reading after click() returns.
  Future<void>.delayed(
    const Duration(minutes: 1),
    () => web.URL.revokeObjectURL(url),
  );
}
