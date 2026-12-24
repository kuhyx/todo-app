/// Lets a sync go on while its slow backup copy is still being written.
library;

import 'dart:developer';

import 'package:crdt_sync/crdt_sync.dart';

/// Queues writes to [inner] and returns at once. Reads do not wait for the
/// queue: whatever is still in it, the primary store already has.
///
/// Used for the GitHub mirror: awaiting its upload of the whole log held back
/// the revision the other devices look at by seconds.
class DeferredMirror implements RemoteStore {
  /// Wraps [inner].
  DeferredMirror(this.inner);

  /// The backend being mirrored to.
  final GitHubClient inner;

  Future<void> _tail = Future.value();

  /// Completes when every queued write has been tried.
  Future<void> drain() => _tail;

  void _queue(String what, Future<void> Function() write) {
    _tail = _tail.then((_) => write()).catchError((Object error) {
      log('mirror $what failed', name: 'todo', error: error);
    });
  }

  @override
  Future<void> putFileText(
    String path,
    String text, {
    required String message,
  }) async =>
      _queue(path, () => inner.putFileText(path, text, message: message));

  @override
  Future<void> deleteFile(String path, {String message = ''}) async =>
      _queue(path, () => inner.deleteFile(path, message: message));

  @override
  Future<List<String>> listDirectory(String path) => inner.listDirectory(path);

  @override
  Future<String?> getFileText(String path) => inner.getFileText(path);

  @override
  Future<bool> canAccessRemote() => inner.canAccessRemote();

  @override
  void close() => inner.close();
}
