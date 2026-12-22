import 'package:todo/data/desktop_backup_client.dart';
import 'package:todo/site/download.dart';
import 'package:todo/site_app.dart';
import 'package:todo/sync/desktop_wrapper.dart';

/// Writes the Markdown export through the desktop wrapper, so an explicit
/// Export still lands at the canonical `~/src/todo/BACKLOG.md` path the user's
/// tooling reads — the browser itself cannot write there.
Future<String> exportBacklog(String markdown, int noteCount) async {
  if (siteApp) {
    downloadText('todo-notes.md', markdown, mimeType: 'text/markdown');
    return 'Downloaded $noteCount notes';
  }
  final client = DesktopBackupClient(baseUrl: servingWrapperOrigin());
  await client.writeBacklog(markdown);
  return 'Exported $noteCount notes to ~/src/todo/BACKLOG.md';
}
