/// A Firebase stand-in that pushes changes to open streams, as the real one
/// does. Not a `*_test.dart`: the runner would fail on the missing `main()`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crdt_sync/crdt_sync.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:todo/data/note.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/sync/live_link.dart';
import 'package:todo/sync/live_notes.dart';

const _url = 'https://x-rtdb.europe-west1.firebasedatabase.app';

/// The live entries of one database, with every open stream on them.
class LiveRtdb {
  /// Entry name (still key-escaped) -> sealed text.
  final Map<String, String> entries = {};

  /// Bodies of the writes, in order.
  final List<Map<String, dynamic>> patches = [];

  /// Requests that were not about the live entries: a full sync's.
  int otherRequests = 0;

  /// Status the next stream requests are answered with.
  int streamStatus = 200;

  final List<StreamController<List<int>>> _streams = [];

  /// How many streams are open now.
  int get listeners => _streams.length;

  /// Answers like Firebase's REST and streaming endpoints.
  late final http.Client client = http_testing.MockClient.streaming((
    request,
    body,
  ) async {
    if (!request.url.path.contains('live-e2e')) otherRequests++;
    if (request.method == 'PATCH') {
      final changes =
          jsonDecode(await body.bytesToString()) as Map<String, dynamic>;
      _apply(changes);
      return http.StreamedResponse(Stream.value(utf8.encode('null')), 200);
    }
    if (request.headers['Accept'] != 'text/event-stream') {
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(entries))),
        200,
      );
    }
    if (streamStatus != 200) {
      return http.StreamedResponse(const Stream.empty(), streamStatus);
    }
    late final StreamController<List<int>> stream;
    stream = StreamController(onCancel: () => _streams.remove(stream));
    _streams.add(stream);
    final now = entries.isEmpty ? null : entries;
    stream.add(_event('put', {'path': '/', 'data': now}));
    return http.StreamedResponse(stream.stream, 200);
  });

  void _apply(Map<String, dynamic> changes) {
    patches.add(changes);
    for (final MapEntry(:key, :value) in changes.entries) {
      value == null ? entries.remove(key) : entries[key] = value as String;
    }
    send('patch', {'path': '/', 'data': changes});
  }

  static List<int> _event(String name, Object? data) =>
      utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n');

  /// Sends one event to every open stream.
  void send(String name, Object? data) {
    for (final stream in _streams) {
      stream.add(_event(name, data));
    }
  }

  /// Hangs up on every open stream.
  Future<void> drop() =>
      Future.wait([for (final stream in _streams.toList()) stream.close()]);

  /// A signed-in client of this database.
  FirebaseRestClient firebase() => FirebaseRestClient(
    databaseUrl: _url,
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

  /// A connection sealing with the key all test devices share.
  Future<LiveLink> link({int key = 7}) async => LiveLink(
    firebase: firebase(),
    key: await E2eKey.fromBytes(List.filled(32, key)),
    databaseUrl: _url,
    streamClient: client,
  );
}

/// One device: its notes and their live half.
class LiveDevice {
  LiveDevice._(this.repository, this.live);

  /// Opens device [name] on [db], holding [seed] from before the start.
  static Future<LiveDevice> open(
    LiveRtdb db,
    String name, {
    List<Note> seed = const [],
    String? Function()? heldBack,
    void Function()? onReconnected,
    Future<LiveLink?> Function()? connect,
  }) async {
    final repository = await NoteRepository.openInMemory(nodeId: name);
    for (final note in seed) {
      await repository.upsert(note);
    }
    return LiveDevice._(
      repository,
      LiveNotes(
        repository: repository,
        connect: connect ?? db.link,
        heldBack: heldBack,
        onReconnected: onReconnected,
      ),
    );
  }

  final NoteRepository repository;
  final LiveNotes live;

  /// The text of every note this device shows.
  Future<Set<String>> texts() async => {
    for (final note in await repository.listNotes()) note.text,
  };

  /// Waits, at most [limit], until [shown] holds for [texts].
  Future<void> until(
    bool Function(Set<String> texts) shown, {
    Duration limit = const Duration(seconds: 1),
  }) async {
    final clock = Stopwatch()..start();
    while (!shown(await texts())) {
      if (clock.elapsed > limit) {
        throw TimeoutException('still ${await texts()}', limit);
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> close() async {
    await live.stop();
    await repository.close();
  }
}

/// Waits, at most 3 s, until [done].
Future<void> eventually(bool Function() done) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(seconds: 3)) {
      throw TimeoutException('never happened');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// A note as the app would save it now.
Note liveNote(String id, String text) {
  final now = DateTime.now();
  return Note(
    id: id,
    text: text,
    priority: Priority.medium,
    status: Status.todo,
    createdAt: now,
    updatedAt: now,
  );
}
