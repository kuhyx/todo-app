/// Opens the app's [LiveLink] from the keystore: the Firebase session plus the
/// derived end-to-end key a full sync has cached there.
library;

import 'package:crdt_sync/crdt_sync.dart';
import 'package:crdt_sync_flutter/crdt_sync_flutter.dart' show keystoreKeyCache;
import 'package:http/http.dart' as http;
import 'package:todo/site_app.dart';
import 'package:todo/sync/firebase_backend.dart';
import 'package:todo/sync/live_link.dart';
import 'package:todo/sync/sync_service.dart';

/// Returns an open link, or null while this device has no Firebase sign-in or
/// no key yet (its first full sync derives and stores one).
///
/// [firebaseFactory] and [httpClient] exist for tests.
Future<LiveLink?> openLiveLink({
  Future<FirebaseRestClient?> Function()? firebaseFactory,
  http.Client? httpClient,
}) async {
  if (siteApp) return null;
  final firebase = await (firebaseFactory ?? openFirebase)();
  if (firebase == null) return null;
  final bytes = await keystoreKeyCache(const SyncService().notesDir).read();
  if (bytes == null || bytes.length != 32) {
    firebase.close();
    return null;
  }
  return LiveLink(
    firebase: firebase,
    key: await E2eKey.fromBytes(bytes),
    databaseUrl: kProject.databaseUrl,
    streamClient: httpClient ?? http.Client(),
    onClose: firebase.close,
  );
}
