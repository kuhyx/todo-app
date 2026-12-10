/// Startup wiring for the sync login's copy on shared storage, so a reinstall
/// comes back signed in with the passphrase and nothing re-typed (utils
/// crdt_sync_flutter "Surviving an uninstall").
///
/// The copy needs All files access, which a fresh install does not have. When
/// it is missing the mirror reports `unavailable`; this asks for it once.
library;

import 'dart:async';
import 'dart:developer' as developer;

import 'package:crdt_sync_flutter/crdt_sync_flutter.dart'
    show LoginMirrorResult, syncLoginMirror;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';

/// Keystore key remembering that the all-files prompt was shown. It lives in
/// the keystore on purpose: an uninstall wipes it, and a reinstall is exactly
/// when the grant is needed again.
const loginMirrorAskedKey = 'todo_login_mirror_asked';

/// Restores and refreshes the mirrored login, then asks for All files access
/// once when it is missing, and restores again right after the grant. Never
/// throws: a phone without the grant just keeps its keystore login.
///
/// The grant is checked directly, not only through `unavailable`: without
/// All files access an existing `login.json` written by an earlier install is
/// simply invisible (no error), so the mirror reports `synced` while nothing
/// was restored.
Future<LoginMirrorResult?> setUpLoginMirror({
  Future<LoginMirrorResult> Function() sync = syncLoginMirror,
  Future<bool> Function() hasAccess = _hasAllFilesAccess,
  Future<bool> Function() asked = _readAsked,
  Future<void> Function() markAsked = _writeAsked,
  Future<void> Function() requestAccess = _requestAllFilesAccess,
}) async {
  try {
    var result = await sync();
    if (result == LoginMirrorResult.disabled) return result;
    if (result != LoginMirrorResult.unavailable && await hasAccess()) {
      return result;
    }
    if (await asked()) return result;
    await markAsked();
    await requestAccess();
    if (await hasAccess()) result = await sync();
    return result;
  } on Object catch (e) {
    developer.log('login mirror setup failed: $e', name: 'TodoSync');
    return null;
  }
}

// Keystore and the system Settings page: platform channels `flutter test` has
// no binding for; the decision above is covered with fakes.
// coverage:ignore-start

const _secure = FlutterSecureStorage();

Future<bool> _hasAllFilesAccess() => Permission.manageExternalStorage.isGranted;

Future<bool> _readAsked() async =>
    await _secure.read(key: loginMirrorAskedKey) != null;

Future<void> _writeAsked() =>
    _secure.write(key: loginMirrorAskedKey, value: '1');

/// Opens Settings -> All files access for this app.
Future<void> _requestAllFilesAccess() async {
  await Permission.manageExternalStorage.request();
}

// coverage:ignore-end
