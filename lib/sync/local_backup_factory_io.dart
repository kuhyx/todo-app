// coverage:ignore-file
// Real-filesystem platform wiring, extracted verbatim from the
// `coverage:ignore` block it previously lived in inside capture_screen.dart.
// It resolves paths from the actual HOME/documents directory, so exercising it
// under test would write outside the sandbox; tests inject an in-memory
// LocalBackup instead. Verified by running the app.
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/sync/local_backup.dart';

/// Builds the platform [LocalBackup] on a `dart:io` host (Android).
///
/// On Android the Markdown backup is written to external storage
/// (`/sdcard/Todo/backup.md`) so it survives an uninstall/reinstall of the
/// app. When the storage permission is not granted we fall back to the app's
/// documents directory (`todo-backlog.md`).
LocalBackup createLocalBackup(NoteRepository repository) {
  // A phone-slot build (SYNC_NAMESPACE=sandbox/slotN) gets its own folder so
  // it never shares the prod app's /sdcard/Todo.
  const ns = String.fromEnvironment('SYNC_NAMESPACE');
  final folder = ns.isEmpty ? 'Todo' : 'Todo-${ns.split('/').last}';
  final externalDir = '/sdcard/$folder';
  final externalPath = '$externalDir/backup.md';

  Future<File> fallbackFile() async {
    if (Platform.isAndroid || Platform.isIOS) {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}/todo-backlog.md');
    }
    final home = Platform.environment['HOME'] ?? Directory.current.path;
    // See backlog_export_io.dart: canonical path is ~/src/todo.
    final dir = Directory('$home/src/todo')..createSync(recursive: true);
    return File('${dir.path}/BACKLOG.md');
  }

  // One permission request per process, shared by the reader and the writer
  // so the first launch asks once and every file access waits for the answer.
  Future<bool>? requesting;
  Future<bool> hasExternalAccess() async {
    if (!Platform.isAndroid) return false;
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      requesting ??= Permission.manageExternalStorage.request().then(
        (status) => status.isGranted,
      );
      return await requesting!;
    } on Exception {
      return false;
    }
  }

  Future<File?> externalFile() async {
    if (!await hasExternalAccess()) return null;
    try {
      final dir = Directory(externalDir);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return File(externalPath);
    } on Exception {
      return null;
    }
  }

  return LocalBackup(
    fetch: repository.listNotes,
    reader: () async {
      // Wait for the all-files grant first: before it exists the backup is
      // invisible, and reading "nothing" would let recovery give up.
      if (await hasExternalAccess()) {
        try {
          final ext = File(externalPath);
          if (ext.existsSync()) return await ext.readAsString();
        } on Exception {
          // ignore
        }
      }
      final fb = await fallbackFile();
      try {
        if (fb.existsSync()) return await fb.readAsString();
      } on Exception {
        // ignore
      }
      return null;
    },
    writer: (markdown) async {
      if (Platform.isAndroid) {
        try {
          final ext = await externalFile();
          if (ext != null) {
            if (!ext.parent.existsSync()) {
              ext.parent.createSync(recursive: true);
            }
            await ext.writeAsString(markdown);
            return;
          }
        } on Exception {
          // fall through to fallback
        }
      }
      final fb = await fallbackFile();
      if (!fb.parent.existsSync()) {
        fb.parent.createSync(recursive: true);
      }
      await fb.writeAsString(markdown);
    },
  );
}
