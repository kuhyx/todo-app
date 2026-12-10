// Copyright 2026 the todo authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:crdt_sync_flutter/crdt_sync_flutter.dart'
    show LoginMirrorResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:todo/sync/login_mirror_setup.dart';

typedef _Outcome = ({LoginMirrorResult? result, int asks, int syncs});

Future<_Outcome> _run(
  LoginMirrorResult first, {
  LoginMirrorResult second = LoginMirrorResult.restored,
  bool granted = true,
  bool grantedAfterAsk = true,
  bool alreadyAsked = false,
  bool syncThrows = false,
}) async {
  var asks = 0;
  var syncs = 0;
  var marked = alreadyAsked;
  final result = await setUpLoginMirror(
    sync: () async {
      if (syncThrows) throw StateError('disk');
      return syncs++ == 0 ? first : second;
    },
    hasAccess: () async => asks == 0 ? granted : grantedAfterAsk,
    asked: () async => marked,
    markAsked: () async => marked = true,
    requestAccess: () async => asks++,
  );
  return (result: result, asks: asks, syncs: syncs);
}

void main() {
  test('mirror off (not Android): nothing to do', () async {
    final o = await _run(LoginMirrorResult.disabled, granted: false);
    expect(o.result, LoginMirrorResult.disabled);
    expect(o.asks, 0);
  });

  test('granted and synced or restored: no prompt', () async {
    for (final r in [LoginMirrorResult.synced, LoginMirrorResult.restored]) {
      final o = await _run(r);
      expect(o.result, r);
      expect(o.asks, 0);
      expect(o.syncs, 1);
    }
  });

  test(
    'no grant (mirror blind, reports synced): asks once, then restores',
    () async {
      final o = await _run(LoginMirrorResult.synced, granted: false);
      expect(o.asks, 1);
      expect(o.syncs, 2);
      expect(o.result, LoginMirrorResult.restored);
    },
  );

  test('unavailable even with the grant: asks once', () async {
    final o = await _run(LoginMirrorResult.unavailable);
    expect(o.asks, 1);
  });

  test('asked and still refused: no second sync, result kept', () async {
    final o = await _run(
      LoginMirrorResult.unavailable,
      granted: false,
      grantedAfterAsk: false,
    );
    expect(o.asks, 1);
    expect(o.syncs, 1);
    expect(o.result, LoginMirrorResult.unavailable);
  });

  test('already asked on an earlier launch: stays quiet', () async {
    final o = await _run(
      LoginMirrorResult.unavailable,
      granted: false,
      alreadyAsked: true,
    );
    expect(o.asks, 0);
    expect(o.result, LoginMirrorResult.unavailable);
  });

  test('a failing mirror never throws and never prompts', () async {
    final o = await _run(LoginMirrorResult.synced, syncThrows: true);
    expect(o.result, isNull);
    expect(o.asks, 0);
  });
}
