import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:todo/desktop/wrapper_server.dart';

import 'wrapper_server_harness.dart';

void main() {
  final h = WrapperHarness()..install();

  group('wrapper e2e passphrase route', () {
    test('serves the shared password once, then 404s', () async {
      final origin = await h.enabledOrigin({'password': 'shared-pw\n'});
      final url = Uri.parse('$origin$kSyncE2ePassphrasePath');
      final first = await http.get(url);
      expect(first.statusCode, HttpStatus.ok);
      expect(first.body, 'shared-pw');
      expect((await http.get(url)).statusCode, HttpStatus.notFound);
    });

    test('is 404 without a password file', () async {
      final origin = await h.enabledOrigin({});
      final url = Uri.parse('$origin$kSyncE2ePassphrasePath');
      expect((await http.get(url)).statusCode, HttpStatus.notFound);
    });
  });
}
