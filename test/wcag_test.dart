/// Every screen, sheet, dialog, empty and error state against WCAG 2.2 level
/// AAA (kuhy, 2027-01-01).
library;

import 'dart:convert';

import 'package:design_system/design_system.dart';
import 'package:design_system/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo/data/note.dart';
import 'package:todo/attachments/image_store_scope.dart';
import 'package:todo/data/note_template.dart';
import 'package:todo/sync/sync_settings.dart';
import 'package:todo/ui/enum_glyphs.dart';
import 'package:todo/ui/cloud_images_settings.dart';
import 'package:todo/ui/note_date_range_field.dart';
import 'package:todo/ui/note_editor_mode.dart';

import 'capture_screen_harness.dart';
import 'fake_image_store.dart';
import 'fake_secure_storage.dart';
import 'github_mirror_harness.dart';
import 'note_editor_harness.dart';
import 'notes_list_harness.dart';
import 'settings_screen_harness.dart';

Future<void> _frames(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _tap(WidgetTester t, String label) async {
  final found = find.bySemanticsLabel(label).first;
  await t.ensureVisible(found);
  await t.pump();
  await t.tap(found);
  await _frames(t);
}

final _seed = [
  note('a', 'Alpha\nwith a second line'),
  note('b', 'Beta', status: Status.done),
];

void main() {
  testWidgets('capture: empty and with a draft', (t) async {
    await pumpCapture(t);
    await expectWcagAaa(t);
    await t.enterText(find.byType(TextField), 'Buy milk');
    await _frames(t);
    await expectWcagAaa(t);
  });

  testWidgets('capture: a failed sync', (t) async {
    await pumpCapture(
      t,
      prefs: configuredPrefs,
      httpClient: MockClient((_) async => http.Response('boom', 500)),
    );
    await _tap(t, 'Sync');
    await expectWcagAaa(
      t,
      except: {
        find.byIcon(Icons.save_outlined):
            'behind the error snack bar while it shows, so not seen',
      },
    );
  });

  testWidgets('capture: guided wizard', (t) async {
    await pumpCapture(t);
    await _tap(t, 'Guided');
    await expectWcagAaa(t);
    await _tap(t, 'Next');
    await expectWcagAaa(t);
    await _tap(t, 'Start');
    await expectWcagAaa(t);
  });

  testWidgets('editor: a guided step', (t) async {
    await pumpEditor(t, initialTemplate: NoteTemplate.llmDesignSpec);
    await expectWcagAaa(t);
  });

  testWidgets('editor: raw', (t) async {
    await pumpEditor(t, initialMode: NoteEditorMode.raw);
    await expectWcagAaa(t);
  });

  testWidgets('list: empty', (t) async {
    await pumpList(t);
    await expectWcagAaa(t);
  });

  testWidgets('list: notes, sort menu, selection', (t) async {
    await pumpList(t, seed: _seed);
    await expectWcagAaa(t);
    await _tap(t, 'Sort');
    await expectWcagAaa(t);
    await t.tapAt(const Offset(2, 2));
    await _frames(t);
    await t.longPress(find.text('Beta'));
    await _frames(t);
    await expectWcagAaa(t);
  });

  testWidgets('list: filter sheet and date picker', (t) async {
    await pumpList(t, seed: _seed);
    await _tap(t, 'Filter');
    await expectWcagAaa(t);
    await t.ensureVisible(find.byType(DateRangeField).first);
    await t.tap(find.byType(DateRangeField).first);
    await _frames(t);
    // The menu is an overlay, not a route, so the check still reads what it
    // covers. The same chip was audited above, before the menu opened.
    final covered = find.descendant(
      of: find.byType(GlyphChips<Status>),
      matching: find.byIcon(Icons.radio_button_unchecked),
    );
    expect(covered.hitTestable(), findsNothing);
    await expectWcagAaa(t, except: {covered: 'under the open menu, not seen'});
    // The audit's narrow window closes the menu.
    if (find.bySemanticsLabel('Custom…').evaluate().isEmpty) {
      await t.tap(find.byType(DateRangeField).first);
      await _frames(t);
    }
    await t.tap(find.bySemanticsLabel('Custom…').last);
    await _frames(t);
    await expectWcagAaa(t);
  });

  testWidgets('list: quick actions sheet', (t) async {
    await pumpList(t, seed: _seed);
    await _tap(t, 'Quick actions');
    await expectWcagAaa(t);
  });

  testWidgets('detail and delete dialog', (t) async {
    await pumpList(t, seed: _seed);
    await t.tap(find.text('Beta'));
    await _frames(t);
    await expectWcagAaa(t);
    await _tap(t, 'Delete note');
    await expectWcagAaa(t);
  });

  testWidgets('settings', (t) async {
    await pumpSettings(t);
    await expectWcagAaa(t);
  });

  testWidgets('sync settings', (t) async {
    await pumpSettings(t);
    await _tap(t, 'Sync settings: Firebase');
    await expectWcagAaa(t);
  });

  testWidgets('github mirror', (t) async {
    await pumpMirror(t);
    await expectWcagAaa(t);
  });

  testWidgets('list: bulk menus and repo picker', (t) async {
    await pumpList(t, seed: _seed);
    await t.tap(find.byKey(const ValueKey('select-mode')));
    await _frames(t);
    await t.tap(find.text('Beta'));
    await _frames(t);
    for (final key in ['bulk-status', 'bulk-priority', 'bulk-assign']) {
      await t.tap(find.byKey(ValueKey(key)));
      await _frames(t);
      await expectWcagAaa(t);
      await t.tapAt(const Offset(2, 2));
      await _frames(t);
    }
  });

  testWidgets('capture: attachment source sheet', (t) async {
    await pumpCapture(t);
    await _tap(t, 'Attach');
    expect(find.bySemanticsLabel('Gallery'), findsOneWidget);
    await expectWcagAaa(t);
  });

  for (final code in [200, 401]) {
    testWidgets('cloud images: after a test that answers $code', (t) async {
      installFakeSecureStorage();
      await t.pumpWidget(
        ImageStoreScope(
          store: FakeImageStore(),
          child: MaterialApp(
            theme: buildLightTheme(),
            darkTheme: buildDarkTheme(),
            home: CloudImagesScreen(
              httpClient: MockClient((_) async => http.Response('', code)),
              showPasswordField: true,
            ),
          ),
        ),
      );
      await _frames(t);
      await expectWcagAaa(t);
      await t.enterText(find.byType(TextField), 'secret');
      await _tap(t, 'Save & test');
      await expectWcagAaa(t);
    });
  }

  testWidgets('github mirror: device code dialog', (t) async {
    var answer = 'authorization_pending';
    final client = MockClient((req) async {
      if (req.url.path.contains('device/code')) {
        return http.Response(
          jsonEncode({
            'device_code': 'dev123',
            'user_code': 'WXYZ-1234',
            'verification_uri': 'https://github.com/login/device',
            'interval': 5,
            'expires_in': 900,
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'error': answer}), 200);
    });
    await pumpMirror(
      t,
      initial: const SyncSettings(
        owner: 'o',
        repo: 'r',
        token: '',
        clientId: 'cid',
      ),
      httpClient: client,
    );
    await expectWcagAaa(t);
    await _tap(t, 'Connect GitHub');
    expect(find.text('WXYZ-1234'), findsOneWidget);
    await expectWcagAaa(t);
    // Close it and refuse the grant, so the poll ends with the test.
    answer = 'access_denied';
    await t.tap(find.byType(IconButton).last);
    await t.pump(const Duration(seconds: 6));
  });
}
