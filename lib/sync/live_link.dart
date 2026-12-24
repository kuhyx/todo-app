/// The fast lane between open devices: one small encrypted entry per changed
/// note, written the moment it is saved and pushed to every open app.
///
/// The full per-device logs stay the durable copy. They are megabytes, so
/// waiting for them made a saved note take half a minute to show elsewhere.
/// An entry here lives only until its writer's next full pass has uploaded it.
///
/// Free of Flutter imports: the CLI and the MCP server use it too.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crdt_sync/crdt_sync.dart';
import 'package:http/http.dart' as http;

/// Where the entries live, beside the full logs. The layout is flat
/// (`<noteId>@<nodeId>`), so one read or one stream covers all of it.
const liveDir = 'todo-sync/live-e2e';

/// Entry name for [noteId] as written by [nodeId]. Per writer, so one device
/// clearing its own entry never drops another's edit of the same note.
String liveKey(String noteId, String nodeId) => '$noteId@$nodeId';

/// The newest clock [nodeId] left in [record], its deletion included; null
/// when that device never changed the note.
Hlc? newestHlc(Record record, String nodeId) {
  Hlc? newest;
  for (final hlc in [
    ?record.deletedHlc,
    for (final (_, hlc) in record.fields.values) hlc,
  ]) {
    if (hlc.nodeId == nodeId && (newest == null || hlc > newest)) newest = hlc;
  }
  return newest;
}

/// An open, signed-in connection to the live entries.
class LiveLink {
  /// Wraps an open [firebase] client, sealing under [key]. [streamClient]
  /// carries the long-lived request; [onClose] releases what [close] must.
  LiveLink({
    required this.firebase,
    required E2eKey key,
    required this.databaseUrl,
    required http.Client streamClient,
    this.onClose,
  }) : _stream = streamClient,
       _cipher = key.cipher(acceptPlaintext: false);

  /// Longest silence before the stream counts as dead. Firebase sends a
  /// keep-alive every 30 s.
  static const silence = Duration(seconds: 75);

  /// The client entries are written with.
  final FirebaseRestClient firebase;

  /// Base URL of the database [firebase] talks to.
  final String databaseUrl;

  /// Runs once on [close].
  final void Function()? onClose;

  final http.Client _stream;
  final E2eCipher _cipher;

  /// Writes [records] as [nodeId]'s entries, all in one request.
  Future<void> send(Iterable<Record> records, String nodeId) async {
    final entries = <String, Object?>{};
    for (final record in records) {
      final key = liveKey(record.id, nodeId);
      entries[encodeKey(key)] = await sealLogText(
        logToJson({record.id: record}),
        _cipher,
        path: '$liveDir/$key',
      );
    }
    await firebase.patchValues(liveDir, entries);
  }

  /// Removes [nodeId]'s entries for [noteIds], all in one request.
  Future<void> remove(Iterable<String> noteIds, String nodeId) =>
      firebase.patchValues(liveDir, {
        for (final id in noteIds) encodeKey(liveKey(id, nodeId)): null,
      });

  /// Every entry there is now, opened.
  Future<Map<String, Log>> fetch() async =>
      await _open(await firebase.getStringMap(liveDir));

  /// Emits the entries present on connecting (possibly none), then each
  /// change as it happens. Ends or fails when the connection does.
  Stream<Map<String, Log>> listen() =>
      Stream.fromFuture(_connect()).asyncExpand(_events);

  Future<http.StreamedResponse> _connect() async {
    final request = http.Request('GET', await _streamUri())
      ..headers['Accept'] = 'text/event-stream';
    final response = await _stream
        .send(request)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw FirebaseSyncError('live stream: HTTP ${response.statusCode}');
    }
    return response;
  }

  Stream<Map<String, Log>> _events(http.StreamedResponse response) {
    var event = '';
    return response.stream
        .timeout(silence)
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .map((line) {
          if (line.startsWith('event:')) event = line.substring(6).trim();
          return line;
        })
        // The token ran out, or the rules said no: only a new connection helps.
        .takeWhile((_) => event != 'cancel' && event != 'auth_revoked')
        .where(
          (line) =>
              line.startsWith('data:') && (event == 'put' || event == 'patch'),
        )
        .asyncMap((line) => _open(_changed(jsonDecode(line.substring(5)))));
  }

  Future<Uri> _streamUri() async {
    final prefix = syncNamespace.isEmpty ? '' : '$syncNamespace/';
    return Uri.parse(
      '$databaseUrl/$prefix${encodePath(liveDir)}.json',
    ).replace(queryParameters: {'auth': await firebase.auth.idToken()});
  }

  /// The text entries in one stream event; removals carry no text.
  Map<String, String> _changed(Object? message) {
    if (message is! Map) return const {};
    final data = message['data'];
    final name = '${message['path']}'.replaceAll('/', '');
    if (name.isNotEmpty) {
      return {if (data is String) decodeKey(name): data};
    }
    if (data is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in data.entries)
        if (value is String) decodeKey('$key'): value,
    };
  }

  /// Opens sealed entries. An unreadable one is left out: its note still
  /// arrives with the writer's full log.
  Future<Map<String, Log>> _open(Map<String, String> sealed) async {
    final out = <String, Log>{};
    for (final MapEntry(:key, :value) in sealed.entries) {
      try {
        out[key] = logFromJson(
          await openLogText(value, _cipher, path: '$liveDir/$key'),
        );
      } on E2eDecryptError {
        continue;
      } on FormatException {
        continue;
      }
    }
    return out;
  }

  /// Ends the stream and releases the clients.
  void close() {
    _stream.close();
    onClose?.call();
  }
}
