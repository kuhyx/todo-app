/// The command line sends and reads single changed notes, like an open app.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crdt_sync/crdt_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo/sync/live_link.dart';

import '../live_rtdb.dart';
import 'cli_harness.dart';

void main() {
  late CliHarness cli;

  setUp(() => cli = CliHarness());
  tearDown(() => cli.dispose());

  Iterable<String> live() =>
      cli.db.files.keys.where((k) => k.startsWith(liveDir));

  test('a write goes out alone first and is cleared after the push', () async {
    await cli.add('first'); // derives and caches the key
    cli.db.methods.clear();
    await cli.add('second');
    final sent = cli.db.methods.indexOf('PATCH');
    expect(sent, isNonNegative);
    expect(sent, lessThan(cli.db.methods.indexOf('PUT')));
    expect(cli.db.methods.where((m) => m == 'PATCH'), hasLength(2));
    expect(live(), isEmpty);
  });

  test('a search finds a note that was only sent live', () async {
    await cli.add('first');
    final key = File('${cli.dir('a')}/e2e_key').readAsStringSync().trim();
    final cipher = (await E2eKey.fromBytes(
      base64.decode(key),
    )).cipher(acceptPlaintext: false);
    final name = liveKey('p1', 'phone');
    final phone = await LiveDevice.open(
      LiveRtdb(),
      'phone',
      seed: [liveNote('p1', 'just saved on the phone')],
    );
    cli.db.files['$liveDir/${encodeKey(name)}'] = await sealLogText(
      logToJson(phone.repository.exportLog()),
      cipher,
      path: '$liveDir/$name',
    );
    await phone.close();

    expect(await cli.run(['--data-dir', cli.dir('a'), '--search', 'phone']), 0);
    expect(cli.out.toString(), contains('just saved on the phone'));
    expect(live(), hasLength(1), reason: 'only its writer clears an entry');
  });
}
