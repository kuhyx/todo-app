// Runs in a real browser only: flutter test --platform chrome <this file>
@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo/site/download.dart';
import 'package:web/web.dart' as web;

void main() {
  test('asks the browser to save under the name, leaving no link', () {
    final clicked = <(String, String)>[];
    final listener = ((web.Event event) {
      final anchor = event.target! as web.HTMLAnchorElement;
      clicked.add((anchor.download, anchor.href));
      event.preventDefault();
    }).toJS;
    web.document.addEventListener('click', listener);
    addTearDown(() => web.document.removeEventListener('click', listener));

    downloadText('notes.md', '# hi');

    expect(clicked.single.$1, 'notes.md');
    expect(clicked.single.$2, startsWith('blob:'));
    expect(web.document.querySelectorAll('a[download]').length, 0);
  });
}
