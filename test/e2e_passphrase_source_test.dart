import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:todo/sync/e2e_passphrase_source.dart';

import 'fake_secure_storage.dart';

void main() {
  group('readE2ePassphrase', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      installFakeSecureStorage(initial: {'crdt_sync_e2e_passphrase': ''});
    });

    test('adopts the wrapper passphrase into the keystore once', () async {
      var calls = 0;
      final client = http_testing.MockClient((request) async {
        calls++;
        return http.Response('from-wrapper', 200);
      });
      final base = Uri.parse('http://127.0.0.1:1/');
      expect(
        await readE2ePassphrase(base: base, client: client),
        'from-wrapper',
      );
      expect(
        await readE2ePassphrase(base: base, client: client),
        'from-wrapper',
      );
      expect(calls, 1);
    });

    test('no wrapper (file:// on Android) is just no passphrase', () async {
      expect(await readE2ePassphrase(base: Uri.parse('file:///')), isNull);
    });

    test('a failing wrapper is no passphrase, not a crash', () async {
      final client = http_testing.MockClient(
        (_) async => http.Response('', 404),
      );
      final base = Uri.parse('http://127.0.0.1:1/');
      expect(await readE2ePassphrase(base: base, client: client), isNull);
      final down = http_testing.MockClient(
        (_) async => throw const SocketException('x'),
      );
      expect(await readE2ePassphrase(base: base, client: down), isNull);
    });
  });
}
