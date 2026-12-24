/// A note saved on one open device shows on the others within a second.
@TestOn('vm')
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo/sync/live_notes.dart';

import 'live_rtdb.dart';

void main() {
  late LiveRtdb db;
  final open = <LiveDevice>[];

  Future<LiveDevice> device(
    String name, {
    String? Function()? heldBack,
    void Function()? onReconnected,
  }) async {
    final it = await LiveDevice.open(
      db,
      name,
      heldBack: heldBack,
      onReconnected: onReconnected,
    );
    open.add(it);
    return it;
  }

  setUp(() => db = LiveRtdb());

  tearDown(() async {
    for (final it in open) {
      await it.close();
    }
    open.clear();
  });

  test('a saved note, its edit and its removal show within 1 s', () async {
    final pc = await device('pc');
    final phone = await device('phone');
    pc.live.start();
    phone.live.start();
    await eventually(() => db.listeners == 2);

    await pc.repository.upsert(liveNote('n1', 'buy milk'));
    await phone.until((texts) => texts.contains('buy milk'));

    await phone.repository.upsert(liveNote('n1', 'buy oat milk'));
    await pc.until((texts) => texts.contains('buy oat milk'));

    await pc.repository.delete('n1');
    await phone.until((texts) => texts.isEmpty);
  });

  test('what others sent before this device opened shows too', () async {
    final pc = await device('pc');
    await pc.repository.upsert(liveNote('n1', 'early'));
    await pc.live.flush();

    final phone = await device('phone');
    phone.live.start();
    await phone.until((texts) => texts.contains('early'));
  });

  test('a caller without a stream pulls', () async {
    final pc = await device('pc');
    await pc.repository.upsert(liveNote('n1', 'early'));
    await pc.live.flush();

    final cli = await device('cli');
    await cli.live.pull();
    expect(await cli.texts(), {'early'});
  });

  test('the database never sees the text', () async {
    final pc = await device('pc');
    await pc.repository.upsert(liveNote('n1', 'my secret'));
    await pc.live.flush();
    expect(db.entries, hasLength(1));
    expect(db.entries.values.single, isNot(contains('my secret')));
  });

  test('received notes are not sent back', () async {
    final pc = await device('pc');
    final phone = await device('phone');
    phone.live.start();
    await eventually(() => db.listeners == 1);
    await pc.repository.upsert(liveNote('n1', 'once'));
    await pc.live.flush();
    await phone.until((texts) => texts.contains('once'));
    await phone.live.flush();
    expect(db.patches, hasLength(1));
  });

  test('a note still being typed waits until it is saved', () async {
    String? draft = 'n1';
    final pc = await device('pc', heldBack: () => draft);
    await pc.repository.upsert(liveNote('n1', 'half a tho'));
    await pc.live.flush();
    expect(db.patches, isEmpty);

    draft = null;
    await pc.live.flush();
    expect(db.entries, hasLength(1));
  });

  test(
    'notes from before the start and imports are left to the full sync',
    () async {
      final pc = await LiveDevice.open(
        db,
        'pc',
        seed: [liveNote('old', 'old')],
      );
      open.add(pc);
      await pc.live.flush();
      expect(db.patches, isEmpty);

      for (var i = 0; i <= LiveNotes.bulk; i++) {
        await pc.repository.upsert(liveNote('n$i', 'import $i'));
      }
      await pc.live.flush();
      expect(db.patches, isEmpty);
    },
  );

  test('a full sync clears its own entries, not what changed since', () async {
    final pc = await device('pc');
    final phone = await device('phone');
    await pc.repository.upsert(liveNote('n1', 'done'));
    await pc.repository.upsert(liveNote('n2', 'changes'));
    await pc.live.flush();
    await phone.live.pull();
    await phone.repository.upsert(liveNote('n1', 'done by phone'));
    await phone.live.flush();

    final covered = pc.live.marks;
    await pc.repository.upsert(liveNote('n2', 'changed'));
    await pc.live.flush();
    await pc.live.settle(covered);
    expect(db.entries.keys, unorderedEquals(['n2@pc', 'n1@phone']));

    await pc.live.settle(pc.live.marks);
    expect(db.entries.keys, ['n1@phone']);
  });

  test('entries left by an earlier run are cleared as well', () async {
    final before = await device('pc');
    await before.repository.upsert(liveNote('n1', 'left over'));
    await before.live.flush();

    final after = await device('pc');
    await after.live.pull();
    await after.live.settle(after.live.marks);
    expect(db.entries, isEmpty);
  });

  test('a dropped stream comes back and asks for what it missed', () async {
    var asked = 0;
    final phone = await device('phone', onReconnected: () => asked++);
    phone.live.start();
    await eventually(() => db.listeners == 1);
    await db.drop();
    await eventually(() => db.listeners == 1 && asked == 1);
    // An expired sign-in ends the stream by event, not by hanging up.
    db.send('auth_revoked', 'credential is no longer valid');
    await eventually(() => db.listeners == 0);
  });

  test('a refused stream is tried again', () async {
    db.streamStatus = 503;
    final phone = await device('phone');
    phone.live.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(db.listeners, 0);
    db.streamStatus = 200;
    await eventually(() => db.listeners == 1);
  });

  test('stopping hangs up, also while still connecting', () async {
    final phone = await device('phone');
    phone.live.start();
    await eventually(() => db.listeners == 1);
    await phone.live.stop();
    expect(db.listeners, 0);

    phone.live.start();
    await phone.live.stop();
    phone.live
      ..start()
      ..start();
    await eventually(() => db.listeners > 0);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(db.listeners, 1);
  });

  test('without a key nothing happens until it is started again', () async {
    var ready = false;
    var failing = true;
    final phone = await LiveDevice.open(
      db,
      'phone',
      connect: () async {
        if (failing) throw StateError('keystore is locked');
        return ready ? await db.link() : null;
      },
    );
    open.add(phone);
    await phone.repository.upsert(liveNote('n1', 'waits'));
    await phone.live.flush(); // fails quietly
    failing = false;
    await phone.live.flush();
    await phone.live.settle(phone.live.marks);
    phone.live.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(db.patches, isEmpty);

    ready = true;
    phone.live.start();
    await eventually(() => db.entries.length == 1);
  });

  test('an unreadable entry does not stop the others', () async {
    final stranger = await LiveDevice.open(
      db,
      'stranger',
      connect: () => db.link(key: 9),
    );
    open.add(stranger);
    await stranger.repository.upsert(liveNote('n1', 'other key'));
    await stranger.live.flush();
    final pc = await device('pc');
    await pc.repository.upsert(liveNote('n2', 'fine'));
    await pc.live.flush();

    final phone = await device('phone');
    phone.live.start();
    await phone.until((texts) => texts.contains('fine'));
    // One entry by itself, and events that are not entries.
    db
      ..send('put', {'path': '/n2@pc', 'data': db.entries['n2@pc']})
      ..send('put', 'nonsense')
      ..send('keep-alive', null);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(await phone.texts(), {'fine'});
  });
}
