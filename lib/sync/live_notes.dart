/// Keeps a [NoteRepository] in step with the other open devices, note by note.
///
/// See `live_link.dart` for what travels and why. Everything here is best
/// effort: whatever does not get through live arrives with the full sync.
library;

import 'dart:async';
import 'dart:developer';
import 'dart:math' show min;

import 'package:crdt_sync/crdt_sync.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/sync/live_link.dart';

/// Sends this device's changed notes at once and merges the others' as they
/// come in.
class LiveNotes {
  /// Creates an idle instance; [start] opens the stream.
  ///
  /// [connect] returns null while this device has no sign-in or key.
  /// [heldBack] names a note still being typed, which is not sent yet.
  /// [onReconnected] runs after a dropped stream is back: changes sent and
  /// cleared in the gap are only in the full logs.
  LiveNotes({
    required this.repository,
    required this.connect,
    this.heldBack,
    this.onReconnected,
  }) {
    _handled.addAll(_ownClocks());
  }

  /// Pause in local changes before they are sent.
  static const quiet = Duration(milliseconds: 400);

  /// More changed notes than this at once is an import: the full sync's job.
  static const bulk = 100;

  static const _firstWait = Duration(seconds: 1);
  static const _longestWait = Duration(seconds: 60);
  static const _requestLimit = Duration(seconds: 10);

  /// The notes being kept in step.
  final NoteRepository repository;

  /// Opens a connection, or null when this device cannot have one yet.
  final Future<LiveLink?> Function() connect;

  /// Id of the note that must not be sent yet.
  final String? Function()? heldBack;

  /// Called when the stream is back after a drop.
  final void Function()? onReconnected;

  /// Own clocks already sent, or left to the full sync, by note id.
  final Map<String, Hlc> _handled = {};

  /// Own entries now in the database, by note id.
  final Map<String, Hlc> _entries = {};

  /// The one connection, shared by the stream and the requests.
  Future<LiveLink?>? _link;
  StreamSubscription<Map<String, Log>>? _events;
  StreamSubscription<void>? _changes;
  Timer? _quietTimer;
  Timer? _retryTimer;
  Duration _wait = _firstWait;
  bool _running = false;
  bool _dropped = false;

  /// Counts openings, so one overtaken by a stop or restart gives up.
  int _opening = 0;
  final Stopwatch _connected = Stopwatch();

  /// Requests and merges run one at a time, in the order asked for.
  Future<void> _tail = Future.value();

  Future<void> _serial(Future<void> Function() body) =>
      _tail = _tail.then((_) => body()).catchError((Object error) {
        log('live sync step failed', name: 'todo', error: error);
      });

  /// Opens the stream; does nothing while it is open or being reopened.
  void start() {
    if (_running) return;
    _running = true;
    _wait = _firstWait;
    unawaited(_open());
  }

  /// Closes the stream, e.g. when the phone app goes to the background.
  Future<void> stop() async {
    _running = false;
    _connected
      ..stop()
      ..reset();
    _retryTimer?.cancel();
    _quietTimer?.cancel();
    final cancelled = _changes?.cancel();
    _changes = null;
    await _hangUp();
    await cancelled;
  }

  Future<void> _hangUp() async {
    _opening++;
    final link = _link;
    _link = null;
    final cancelled = _events?.cancel();
    _events = null;
    await cancelled;
    try {
      (await link)?.close();
    } on Object catch (error) {
      // Whoever asked for this connection has handled its failure.
      log('live link never opened', name: 'todo', error: error);
    }
  }

  /// The open connection, or a new one; null while this device cannot have
  /// one, which is asked again next time.
  Future<LiveLink?> _linked() async {
    final link = _link ??= connect();
    LiveLink? open;
    try {
      return open = await link;
    } finally {
      if (open == null && identical(_link, link)) _link = null;
    }
  }

  Future<void> _open() async {
    final opening = ++_opening;
    final LiveLink? link;
    try {
      link = await _linked();
    } on Object catch (error) {
      if (opening == _opening) _retry(error);
      return;
    }
    if (opening != _opening) return;
    if (link == null) {
      // No sign-in or key yet; the caller starts again once a sync worked.
      _running = false;
      return;
    }
    _changes ??= repository.changes.listen((_) {
      _quietTimer?.cancel();
      _quietTimer = Timer(quiet, () => unawaited(flush()));
    });
    var first = true;
    _events = link.listen().listen(
      (entries) {
        unawaited(_serial(() => merge(entries)));
        if (!first) return;
        first = false;
        _connected
          ..reset()
          ..start();
        unawaited(flush());
        if (_dropped) onReconnected?.call();
        _dropped = false;
      },
      onError: _retry,
      onDone: () => _retry('stream ended'),
      cancelOnError: true,
    );
  }

  void _retry(Object reason) {
    if (!_running) return;
    log('live stream: $reason', name: 'todo');
    // Only a connection that held counts as one: a server that hangs up at
    // once must not be asked every second.
    if (_connected.elapsed > LiveLink.silence) _wait = _firstWait;
    _connected
      ..stop()
      ..reset();
    _dropped = true;
    unawaited(_hangUp());
    _retryTimer?.cancel();
    _retryTimer = Timer(_wait, () => unawaited(_open()));
    _wait = Duration(seconds: min(_wait.inSeconds * 2, _longestWait.inSeconds));
  }

  /// Merges [entries] into the local notes, writing only when they add
  /// something: every reconnect replays what is still there.
  Future<void> merge(Map<String, Log> entries) async {
    final local = repository.exportLog();
    var incoming = <String, Record>{};
    for (final entry in entries.values) {
      incoming = mergeLogs(incoming, entry);
    }
    incoming.removeWhere((id, record) {
      final mine = local[id];
      return mine != null && mergeRecord(mine, record) == mine;
    });
    if (incoming.isNotEmpty) await repository.importLog(incoming);
    // Own entries left by an earlier run: the next full sync clears them.
    for (final MapEntry(:key, :value) in entries.entries) {
      for (final record in value.values) {
        final hlc = newestHlc(record, repository.nodeId);
        if (hlc != null && key == liveKey(record.id, repository.nodeId)) {
          _entries.putIfAbsent(record.id, () => hlc);
        }
      }
    }
  }

  /// Merges everything the other devices have sent, unless the stream is
  /// already bringing it in.
  Future<void> pull() => _serial(() async {
    if (connected) return;
    final link = await _linked();
    if (link != null) await merge(await link.fetch().timeout(_requestLimit));
  });

  /// Whether the stream is up, so the others' changes come in by themselves.
  bool get connected => _connected.isRunning;

  /// Sends every local change not sent yet. Never throws; a failed send is
  /// tried again on the next change or reconnect. False when something is
  /// left to the full sync.
  Future<bool> flush() async {
    var sent = false;
    await _serial(() async => sent = await _flush());
    return sent;
  }

  Future<bool> _flush() async {
    final held = heldBack?.call();
    final due = _ownClocks()
      ..removeWhere((id, hlc) {
        final done = _handled[id];
        return id == held || (done != null && done >= hlc);
      });
    if (due.isEmpty) return true;
    if (due.length <= bulk) {
      final link = await _linked();
      if (link == null) return false;
      final local = repository.exportLog();
      await link
          .send([for (final id in due.keys) local[id]!], repository.nodeId)
          .timeout(_requestLimit);
      _entries.addAll(due);
    }
    _handled.addAll(due);
    return due.length <= bulk;
  }

  /// Own entries a full sync starting now will contain; for [settle].
  Map<String, Hlc> get marks => Map.of(_entries);

  /// Clears the entries in [covered] that did not change since, once a full
  /// sync that started after taking them has uploaded this device's log.
  Future<void> settle(Map<String, Hlc> covered) => _serial(() async {
    final ids = [
      for (final MapEntry(:key, :value) in covered.entries)
        if (_entries[key] == value) key,
    ];
    if (ids.isEmpty) return;
    final link = await _linked();
    if (link == null) return;
    await link.remove(ids, repository.nodeId).timeout(_requestLimit);
    ids.forEach(_entries.remove);
  });

  /// This device's newest clock in every note it ever changed.
  Map<String, Hlc> _ownClocks() {
    final own = <String, Hlc>{};
    for (final record in repository.exportLog().values) {
      final hlc = newestHlc(record, repository.nodeId);
      if (hlc != null) own[record.id] = hlc;
    }
    return own;
  }
}
