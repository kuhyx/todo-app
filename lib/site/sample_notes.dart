/// Invented notes a first-time visitor of the public browser build finds.
library;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo/data/note.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/data/repo_note.dart';

/// Remembers that the samples were offered, so deleting them sticks.
const kSampleNotesSeeded = 'site.sampleNotesSeeded';

const List<({String text, Priority priority, Status status})> _samples = [
  (
    text:
        'Welcome to todo\n\nType in the box and it is saved as you go. '
        'Everything stays in this browser: nothing is sent anywhere.\n\n'
        '- The check mark starts a new note\n'
        '- The list button shows all notes\n'
        '- The paperclip attaches a photo or a file\n'
        '- Settings can export your notes as a Markdown file',
    priority: Priority.high,
    status: Status.todo,
  ),
  (
    text: 'Groceries\n\n- oat milk\n- tomatoes\n- rye bread\n- coffee beans',
    priority: Priority.medium,
    status: Status.todo,
  ),
  (
    text:
        'Weekend trip\n\nBook the morning train, pack rain jackets, '
        'ask Sam to water the plants.',
    priority: Priority.low,
    status: Status.inProgress,
  ),
  (
    text: 'Renew the library card',
    priority: Priority.medium,
    status: Status.done,
  ),
];

/// Adds the samples to an empty [repository], once per browser.
Future<void> seedSampleNotes(NoteRepository repository) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kSampleNotesSeeded) ?? false) return;
  if ((await repository.listNotes()).isEmpty) {
    final now = DateTime.now();
    for (final (i, sample) in _samples.indexed) {
      final at = now.subtract(Duration(days: i, minutes: 5));
      await repository.upsert(
        Note(
          id: 'sample-$i',
          text: sample.text,
          priority: sample.priority,
          status: sample.status,
          createdAt: at,
          updatedAt: at,
        ),
      );
    }
    final task = await addRepoTask(
      repository,
      repo: 'example/garden',
      title: 'Fix the leaking tap',
      body: 'The washer is worn. A half-inch one fits.',
    );
    await repository.upsert(task.note);
  }
  await prefs.setBool(kSampleNotesSeeded, true);
}
