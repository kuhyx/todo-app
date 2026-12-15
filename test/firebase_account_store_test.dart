import 'package:crdt_sync/crdt_sync.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo/sync/firebase_account_store.dart';

import 'fake_secure_storage.dart';

const _storage = FlutterSecureStorage();

Future<bool> _optedOut() async =>
    await _storage.read(key: kSyncAccountOptOutKey) != null;

Future<void> _seedSession() => credentialStore().save(
  FirebaseCredentials(
    idToken: 'id',
    refreshToken: 'refresh',
    expiresAt: DateTime.utc(2030),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(installFakeSecureStorage);

  group('clearAccount', () {
    test('a Disconnect of a live session opts out', () async {
      await _seedSession();
      await saveAccount(const FirebaseAccount(email: 'a@b.c', password: ''));

      await clearAccount();

      expect(await _optedOut(), isTrue);
      expect(await storedAccount(), isNull);
      expect(await credentialStore().load(), isNull);
    });

    test('a rejected login with no session does not opt out', () async {
      // Bug of `2026-12-15`. One bad `login` set the `flag` for good.
      await saveAccount(
        const FirebaseAccount(email: 'a@b.c', password: 'wrong'),
      );

      await clearAccount();

      expect(await _optedOut(), isFalse);
      expect(await storedAccount(), isNull);
    });
  });

  test('saveAccount lifts an earlier opt-out', () async {
    await _storage.write(key: kSyncAccountOptOutKey, value: 'true');

    await saveAccount(const FirebaseAccount(email: 'a@b.c', password: ''));

    expect(await _optedOut(), isFalse);
    expect((await storedAccount())?.email, 'a@b.c');
  });
}
