/// Attachments kept in the visitor's own browser (public browser build).
///
/// The app's [ImageStore] over the generic [BlobStore]; a file's key is its
/// ref's path.
library;

import 'dart:typed_data';

import 'package:todo/attachments/image_store_api.dart';
import 'package:todo/images/attachment_ref.dart';
import 'package:todo/images/image_processing.dart' show looksLikeImage;
import 'package:todo/site/blob_store.dart';

/// Re-encodes a picture, or returns null when the bytes cannot be decoded.
typedef PrepareImage = Future<Uint8List?> Function(Uint8List bytes);

/// [ImageStore] over IndexedDB.
class BrowserImageStore extends ImageStore {
  /// Creates a store keeping its files in [_files].
  BrowserImageStore(this._files, {required this.prepare});

  /// IndexedDB database name.
  static const databaseName = 'todo-attachments';

  final BlobStore _files;

  /// Turns a picture into the JPEG that is kept.
  final PrepareImage prepare;

  Future<void> _put(AttachmentRef ref, Uint8List bytes) async {
    try {
      await _files.put(ref.relativePath, bytes);
    } on Object {
      throw const ImageStoreException(
        'The browser could not store the file (is its storage full?)',
      );
    }
    notifyListeners();
  }

  @override
  Future<AttachmentRef?> attach(String noteId, Uint8List bytes) async {
    if (!looksLikeImage(bytes)) return null;
    final jpeg = await prepare(bytes);
    if (jpeg == null) return null;
    final ref = AttachmentRef.create(noteId);
    await _put(ref, jpeg);
    return ref;
  }

  @override
  Future<Attachment> attachFile(String noteId, XFile file) async {
    final bytes = await file.readAsBytes();
    if (await attach(noteId, bytes) case final image?) {
      return Attachment(ref: image, name: file.name, isImage: true);
    }
    final ref = AttachmentRef.forFile(noteId, file.name);
    await _put(ref, bytes);
    return Attachment(ref: ref, name: file.name, isImage: false);
  }

  /// Drops every file no note in [noteTexts] links to.
  ///
  /// Run at start only: there is no second copy, and during a session a file
  /// can be stored a moment before the note that links it is.
  Future<void> prune(Iterable<String> noteTexts) {
    final kept = {
      for (final ref in attachmentRefsAcross(noteTexts)) ref.relativePath,
    };
    return _files.delete(_files.keys.where((key) => !kept.contains(key)));
  }

  /// Nothing to upload or fetch, and pruning waits for the next start.
  @override
  Future<void> reconcile(Iterable<String> noteTexts) async {}

  @override
  ImageSource sourceFor(AttachmentRef ref) =>
      switch (_files.urlOf(ref.relativePath)) {
        final url? => NetworkImageSource(url),
        null => const MissingImageSource(),
      };

  @override
  bool isPending(AttachmentRef ref) => false;

  @override
  Future<int?> sizeOf(AttachmentRef ref) async =>
      _files.sizeOf(ref.relativePath);

  @override
  Future<ImageStoreStatus> status() async =>
      const ImageStoreStatus(configured: false, pending: 0);
}
