import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/site/sample_notes.dart';

void main() {
  Future<NoteRepository> repository() => NoteRepository.openInMemory();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('seeds an empty store once, so a deletion sticks', () async {
    final repo = await repository();
    await seedSampleNotes(repo);
    final seeded = await repo.listNotes();
    expect(seeded, hasLength(5));

    for (final note in seeded) {
      await repo.delete(note.id);
    }
    await seedSampleNotes(repo);
    expect(await repo.listNotes(), isEmpty);
  });
}
