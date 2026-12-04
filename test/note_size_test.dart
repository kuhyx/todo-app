// The 15 KB note cap (kuhy, 2026-12-04): the editor refuses typing past it,
// add_task starts a new repo note rather than append past it.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo/data/note.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/data/note_size.dart';
import 'package:todo/data/repo_note.dart';
import 'package:todo/ui/note_editor.dart';
import 'package:todo/ui/note_size_formatter.dart';

import 'note_editor_harness.dart';

const _repo = 'kuhyx/wake-alarm';
final _big = 'x' * (kMaxNoteBytes - 100);

Note _n(String id, String text, int day) => Note(
  id: id,
  text: text,
  priority: Priority.medium,
  status: Status.todo,
  createdAt: DateTime.utc(2026, 10, day),
  updatedAt: DateTime.utc(2026, 10, day),
  repo: _repo,
);

TextEditingValue _v(String text) => TextEditingValue(text: text);

void main() {
  test('the cap counts UTF-8 bytes', () {
    expect(noteBytes('ą'), 2);
    expect(noteFits('x' * kMaxNoteBytes), isTrue);
    expect(noteFits('ą' * (kMaxNoteBytes ~/ 2 + 1)), isFalse);
  });

  group('NoteSizeFormatter', () {
    test('lets an edit through while the note fits', () {
      final f = NoteSizeFormatter(() => 'ab');
      expect(f.formatEditUpdate(_v('ab'), _v('abc')).text, 'abc');
    });

    test('refuses growth past the cap and says so', () {
      var refused = 0;
      final f = NoteSizeFormatter(() => _big, onRefused: () => refused++);
      final out = f.formatEditUpdate(_v(_big), _v('$_big${'y' * 200}'));
      expect(out.text, _big);
      expect(refused, 1);
    });

    test('always lets an over-cap note shrink', () {
      final over = 'x' * (kMaxNoteBytes + 10);
      final f = NoteSizeFormatter(() => over);
      expect(f.formatEditUpdate(_v(over), _v('x')).text, 'x');
    });
  });

  testWidgets('the raw editor refuses a paste past 15 KB', (tester) async {
    final emitted = await pumpEditor(
      tester,
      initialText: _big,
      initialMode: NoteEditorMode.raw,
    );
    await tester.enterText(find.byType(TextField), '$_big${'y' * 200}');
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, _big);
    expect(emitted.where((t) => t.contains('y')), isEmpty);
    await tester.enterText(find.byType(TextField), '${_big}y');
    await tester.pump();
    expect(field.controller!.text, '${_big}y');
  });

  group('addRepoTask', () {
    late NoteRepository repo;
    setUp(() async => repo = await NoteRepository.openInMemory());
    tearDown(() => repo.close());

    test('a full note is skipped: the task starts a new one', () async {
      await repo.upsert(_n('full', 'wake-alarm todos\n\n## A\n$_big', 1));
      final r = await addRepoTask(
        repo,
        repo: _repo,
        title: 'B',
        body: 'b' * 200,
      );
      expect(r.appended, isFalse);
      expect(r.note.id, isNot('full'));
      expect(r.note.text, 'wake-alarm todos\n\n## B\n${'b' * 200}');
    });

    test('the oldest open note that still fits takes it', () async {
      await repo.upsert(_n('full', 'T\n\n## A\n$_big', 1));
      await repo.upsert(_n('room', 'T\n\n## A\nsmall', 2));
      final r = await addRepoTask(
        repo,
        repo: _repo,
        title: 'B',
        body: 'b' * 200,
      );
      expect(r.appended, isTrue);
      expect(r.note.id, 'room');
    });
  });
}
