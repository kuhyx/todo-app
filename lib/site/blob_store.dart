/// Files kept in the visitor's own browser: bytes in IndexedDB, shown and
/// downloaded through object URLs.
///
/// Knows nothing about the app, so other apps can copy it as it is. What the
/// browser provides is injected (see `blob_platform_web.dart`), so this runs
/// under test.
library;

import 'dart:typed_data';

import 'package:idb_shim/idb.dart';

/// Makes a URL the page can show [bytes] from.
typedef MakeObjectUrl = String Function(Uint8List bytes, String mimeType);

const _mimeTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'pdf': 'application/pdf',
  'txt': 'text/plain',
};

/// Keyed files over IndexedDB. A key's extension gives its MIME type.
class BlobStore {
  BlobStore._(this._db, this._makeUrl, this._revokeUrl);

  static const _objects = 'files';

  final Database _db;
  final MakeObjectUrl _makeUrl;
  final void Function(String url) _revokeUrl;

  // Held in memory so [urlOf] can answer at once, as a widget build needs.
  final Map<String, ({String url, int size})> _files = {};

  /// Opens [database] and loads what it holds.
  static Future<BlobStore> open(
    IdbFactory factory, {
    required String database,
    required MakeObjectUrl makeUrl,
    required void Function(String url) revokeUrl,
  }) async {
    final db = await factory.open(
      database,
      version: 1,
      onUpgradeNeeded: (event) => event.database.createObjectStore(_objects),
    );
    final store = BlobStore._(db, makeUrl, revokeUrl);
    final txn = db.transaction(_objects, idbModeReadOnly);
    await for (final cursor
        in txn.objectStore(_objects).openCursor(autoAdvance: true)) {
      store._remember(
        cursor.key as String,
        Uint8List.fromList((cursor.value as List).cast<int>()),
      );
    }
    await txn.completed;
    return store;
  }

  /// Keys of every stored file.
  Iterable<String> get keys => _files.keys;

  /// Object URL of [key], or null when there is no such file.
  String? urlOf(String key) => _files[key]?.url;

  /// Size of [key] in bytes, or null when there is no such file.
  int? sizeOf(String key) => _files[key]?.size;

  /// Stores [bytes] under [key]. Throws when the browser refuses (quota).
  Future<void> put(String key, Uint8List bytes) async {
    final txn = _db.transaction(_objects, idbModeReadWrite);
    await txn.objectStore(_objects).put(bytes, key);
    await txn.completed;
    _remember(key, bytes);
  }

  /// Removes [keys]; unknown ones are ignored.
  Future<void> delete(Iterable<String> keys) async {
    final gone = keys.where(_files.containsKey).toList();
    if (gone.isEmpty) return;
    final txn = _db.transaction(_objects, idbModeReadWrite);
    for (final key in gone) {
      await txn.objectStore(_objects).delete(key);
    }
    await txn.completed;
    for (final key in gone) {
      _revokeUrl(_files.remove(key)!.url);
    }
  }

  void _remember(String key, Uint8List bytes) {
    final extension = key.split('.').last.toLowerCase();
    final mime = _mimeTypes[extension] ?? 'application/octet-stream';
    if (_files[key] case final old?) _revokeUrl(old.url);
    _files[key] = (url: _makeUrl(bytes, mime), size: bytes.length);
  }
}
