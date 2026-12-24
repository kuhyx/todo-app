import 'dart:async';

import 'package:crdt_sync/crdt_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo/data/note.dart';
import 'package:todo/data/note_record.dart';
import 'package:todo/ui/capture_screen.dart';

import 'capture_screen_harness.dart';
import 'e2e_github_header.dart';
import 'fake_note_repository.dart';
import 'text_free_guard.dart';

/// The shared fake exports an empty log, so a new note would change nothing
/// and never be pushed; this one exports what was saved.
class _ExportingRepository extends FakeNoteRepository {
  final Log _log = {};

  @override
  Future<void> upsert(Note note) async {
    final hlc = Hlc(wallTimeMs: _log.length + 1, counter: 0, nodeId: nodeId);
    _log[note.id] = Record(id: note.id, fields: noteFields(note, hlc));
    await super.upsert(note);
  }

  @override
  Log exportLog() => {..._log};
}

/// A GitHub stand-in that lists the pushes of this device's own log in
/// [pushes], each answered once [gate] (when given) completes.
MockClient _pushRecorder(List<String> pushes, {Future<void>? gate}) =>
    e2eMock((req) async {
      if (req.method == 'PUT') {
        if (req.url.path.endsWith('/fake-node.json')) {
          pushes.add(req.url.path);
          await gate;
        }
        return http.Response('{}', 200);
      }
      if (!req.url.path.contains('/contents/')) return http.Response('{}', 200);
      return http.Response('', 404);
    });

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> _saveNote(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump();
  await tester.tap(find.byIcon(Icons.check));
}

void main() {
  testWidgets('saving a note pushes it without a focus change', (tester) async {
    final pushes = <String>[];
    await pumpCapture(
      tester,
      prefs: configuredPrefs,
      repository: _ExportingRepository(),
      httpClient: _pushRecorder(pushes),
    );
    await _settle(tester);
    pushes.clear();

    await _saveNote(tester, 'propagate me');
    await _settle(tester);

    expect(pushes, hasLength(1));
  });

  testWidgets('coming back to the app pulls', (tester) async {
    final methods = <String>[];
    await pumpCapture(
      tester,
      prefs: configuredPrefs,
      httpClient: recordingMock(methods),
    );
    await _settle(tester);
    methods.clear();

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);

    expect(methods, isNotEmpty);

    // That sync covers the focus loss before it: no second one follows.
    methods.clear();
    await tester.pump(CaptureScreen.autoSyncDebounce);
    await _settle(tester);
    expect(methods, isEmpty);
  });

  testWidgets('a note saved during a sync goes out in the next one', (
    tester,
  ) async {
    final pushes = <String>[];
    final gate = Completer<void>();
    await pumpCapture(
      tester,
      prefs: configuredPrefs,
      repository: _ExportingRepository(),
      httpClient: _pushRecorder(pushes, gate: gate.future),
    );
    await _settle(tester);
    // The launch sync has exported its log and now hangs on the upload, so
    // the note below is not in it.
    expect(pushes, hasLength(1));

    await _saveNote(tester, 'saved mid-sync');
    await _settle(tester);
    expect(pushes, hasLength(1));
    gate.complete();
    await _settle(tester);

    expect(pushes, hasLength(2));
  });

  testWidgets('a stuck sync is reported and does not block the next', (
    tester,
  ) async {
    var requests = 0;
    final client = MockClient((_) {
      requests++;
      return Completer<http.Response>().future;
    });
    await pumpCapture(
      tester,
      prefs: configuredPrefs,
      repository: _ExportingRepository(),
      httpClient: client,
    );
    await _settle(tester);
    await tester.pump(CaptureScreen.autoSyncTimeout);
    await _settle(tester);
    expect(spoken('Sync failed'), findsOneWidget);

    final before = requests;
    await _saveNote(tester, 'after the hang');
    await _settle(tester);
    expect(requests, greaterThan(before));
    await tester.pump(CaptureScreen.autoSyncTimeout);
  });
}
