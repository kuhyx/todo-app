/// A slow GitHub backup must not hold back what the other devices wait for.
@TestOn('vm')
library;

import 'dart:async';

import 'package:crdt_sync/crdt_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/sync/deferred_mirror.dart';
import 'package:todo/sync/run_sync.dart';
import 'package:todo/sync/sync_settings.dart';

import 'cli/fake_rtdb.dart';
import 'fake_secure_storage.dart';
import 'live_rtdb.dart';

FirebaseRestClient _firebase(http.Client client) => FirebaseRestClient(
  databaseUrl: 'https://x-rtdb.europe-west1.firebasedatabase.app',
  auth: FirebaseTokenProvider(
    apiKey: 'k',
    store: InMemoryCredentialStore(
      FirebaseCredentials(
        idToken: 'id',
        refreshToken: 'rt',
        expiresAt: DateTime.utc(2099),
      ),
    ),
  ),
  httpClient: client,
);

/// The repository is there, the file asked for is not.
http.Response _missing(http.Request request) =>
    http.Response('{}', request.url.path.contains('/contents/') ? 404 : 200);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    installFakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
  });

  test('the revision is out before GitHub has answered', () async {
    final repo = await NoteRepository.openInMemory(nodeId: 'me');
    addTearDown(repo.close);
    await repo.upsert(liveNote('n1', 'hello'));
    final db = FakeRtdb();
    final github = Completer<void>();
    final puts = <String>[];
    var finished = false;
    final run =
        runSync(
          repo,
          const SyncSettings(owner: 'kuhyx', repo: 'syncs', token: 'tok'),
          httpClient: http_testing.MockClient((request) async {
            if (request.method != 'PUT') return _missing(request);
            await github.future;
            puts.add(request.url.path);
            return http.Response('{}', 200);
          }),
          firebaseFactory: () async => _firebase(db.client),
          stateStore: InMemorySyncStateStore(),
        ).then((result) {
          finished = true;
          return result;
        });

    await eventually(() => db.files.keys.any((k) => k.contains('revs-e2e/me')));
    expect(puts, isEmpty);
    expect(finished, isFalse, reason: 'the backup is still being written');

    github.complete();
    expect((await run).syncResult.pushed, isTrue);
    expect(puts.where((path) => path.contains('notes-e2e')), isNotEmpty);
  });

  test('writes go out in order, a failed one is skipped', () async {
    final seen = <String>[];
    final mirror = DeferredMirror(
      GitHubClient(
        owner: 'o',
        repo: 'r',
        token: 't',
        httpClient: http_testing.MockClient((request) async {
          seen.add('${request.method} ${request.url.pathSegments.last}');
          if (request.url.path.endsWith('/a')) return http.Response('no', 500);
          return request.method == 'PUT'
              ? http.Response('{}', 200)
              : _missing(request);
        }),
      ),
    );
    await mirror.putFileText('d/a', 'x', message: 'm');
    await mirror.putFileText('d/b', 'x', message: 'm');
    await mirror.deleteFile('d/c');
    expect(seen, isEmpty);
    expect(await mirror.getFileText('d/x'), isNull);
    expect(await mirror.listDirectory('d'), isEmpty);
    await mirror.drain();
    expect(seen.indexOf('PUT b'), greaterThan(seen.indexOf('GET a')));
    expect(await mirror.canAccessRemote(), isTrue);
    mirror.close();
  });
}
