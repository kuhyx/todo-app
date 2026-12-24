/// Saving on the capture screen sends that note alone, before the full sync.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo/data/app_settings.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/sync/local_backup.dart';
import 'package:todo/sync/open_live_link.dart';
import 'package:todo/ui/capture_screen.dart';
import 'package:crdt_sync/crdt_sync.dart';

import 'fake_secure_storage.dart';
import 'live_rtdb.dart';

final _key = {
  'crdt_sync_e2e_key:todo-sync/notes': base64.encode(List.filled(32, 7)),
};

void main() {
  test('no link without a sign-in or a key', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final db = LiveRtdb();
    installFakeSecureStorage();
    expect(await openLiveLink(firebaseFactory: () async => null), isNull);
    expect(
      await openLiveLink(firebaseFactory: () async => db.firebase()),
      isNull,
    );
    installFakeSecureStorage(initial: _key);
    final link = await openLiveLink(firebaseFactory: () async => db.firebase());
    expect(link, isNotNull);
    link!.close();
  });

  testWidgets('a saved note goes out at once, a draft does not', (
    tester,
  ) async {
    final db = LiveRtdb();
    final phone = (await tester.runAsync(() => LiveDevice.open(db, 'phone')))!;
    final repository = (await tester.runAsync(
      () => NoteRepository.openInMemory(nodeId: 'pc'),
    ))!;
    // A GitHub token is what lets full syncs run here.
    SharedPreferences.setMockInitialValues({'sync.token': 'x'});
    installFakeSecureStorage(initial: _key);
    await tester.pumpWidget(
      MaterialApp(
        home: CaptureScreen(
          repository: repository,
          appSettings: ValueNotifier(const AppSettings(advancedMode: false)),
          httpClient: db.client,
          firebaseFactory: () async => db.firebase(),
          stateStore: InMemorySyncStateStore(),
          localBackup: LocalBackup(
            fetch: repository.listNotes,
            reader: () async => null,
            writer: (_) async {},
            debounce: Duration.zero,
          ),
        ),
      ),
    );
    // Real time and frames by turns: sealing a note is real work.
    Future<void> run(bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 5));
      }
      expect(done(), isTrue);
    }

    bool sent() => db.entries.keys.any((name) => name.endsWith('@pc'));

    await run(() => db.listeners == 1);
    await tester.enterText(find.byType(TextField).first, 'from the pc');
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(sent(), isFalse);

    await tester.tap(find.byIcon(Icons.check));
    await run(sent);
    await tester.runAsync(phone.live.pull);
    expect(
      await tester.runAsync(phone.texts),
      contains(contains('from the pc')),
    );

    // The full sync, which blocks a browser for seconds, waits for quiet:
    // while something is being typed it does not start.
    final before = db.otherRequests;
    bool full() => db.otherRequests > before;
    await tester.enterText(find.byType(TextField).first, 'still typing');
    await tester.pump(CaptureScreen.quietSyncDelay * 1.5);
    expect(full(), isFalse);
    await tester.tap(find.byIcon(Icons.check));
    await run(() => db.entries.keys.where((n) => n.endsWith('@pc')).length > 1);
    await tester.pump(CaptureScreen.quietSyncDelay ~/ 2);
    expect(full(), isFalse);
    await tester.pump(CaptureScreen.quietSyncDelay);
    await run(full);

    // And the other way round: it shows here without any sync.
    await tester.runAsync(() async {
      await phone.repository.upsert(liveNote('p1', 'from the phone'));
      await phone.live.flush();
    });
    await run(() => repository.exportLog().containsKey('p1'));

    // Leaving the app hangs up; coming back connects again.
    final binding = tester.binding;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await run(() => db.listeners == 0);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await run(() => db.listeners == 1);

    await tester.pumpWidget(const SizedBox());
    await run(() => db.listeners == 0);
    await tester.pump(const Duration(minutes: 3));
    await tester.runAsync(phone.close);
  });
}
