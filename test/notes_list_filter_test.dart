import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo/data/note.dart';
import 'package:todo/data/note_repository.dart';
import 'package:todo/ui/notes_list_screen.dart';

import 'fake_note_repository.dart';

import 'notes_list_harness.dart';
import 'text_free_guard.dart';

/// Opens a date field's menu and picks [entry].
Future<void> pickRange(WidgetTester tester, String field, String entry) async {
  await tester.tap(find.byTooltip(field));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  // The other date field shows its own choice, and stands after the open menu.
  await tester.tap(
    find.descendant(of: find.byType(MenuItemButton), matching: spoken(entry)),
  );
  await tester.pump();
}

void main() {
  testWidgets('a Created date preset sets a created range on the filter', (
    tester,
  ) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await pickRange(tester, 'Created', 'Today');
    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.createdFrom, isNotNull);
    expect(repo.lastFilter!.createdTo, isNotNull);
  });

  testWidgets('clearing the search box resets the query', (tester) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.enterText(find.byType(TextField), 'foo');
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.lastFilter!.query, 'foo');

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.query, isEmpty);
  });

  testWidgets('renders relative-time labels for varied ages', (tester) async {
    final now = DateTime.now();
    Note aged(String id, Duration ago) => Note(
      id: id,
      text: 'note $id',
      priority: Priority.medium,
      status: Status.todo,
      createdAt: now.subtract(ago),
      updatedAt: now.subtract(ago),
    );
    await pumpList(
      tester,
      seed: [
        aged('s', const Duration(seconds: 10)),
        aged('m', const Duration(minutes: 5)),
        aged('h', const Duration(hours: 2)),
        aged('d', const Duration(days: 3)),
      ],
    );

    expect(find.text('0m'), findsOneWidget);
    expect(find.text('5m'), findsOneWidget);
    expect(find.text('2h'), findsOneWidget);
    expect(find.text('3d'), findsOneWidget);
  });

  testWidgets('Clear all resets the filter sheet to the default', (
    tester,
  ) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Done')); // non-default status
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Clear all'));
    await tester.pump();
    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.statuses, {Status.todo, Status.inProgress});
  });

  testWidgets('a date range can be set then cleared with Any', (tester) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await pickRange(tester, 'Created', '7 days');
    await pickRange(tester, 'Created', 'Any'); // clear that range
    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.createdFrom, isNull);
  });

  testWidgets('Custom… opens a date picker (cancel keeps no range)', (
    tester,
  ) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await pickRange(tester, 'Created', 'Custom…');
    await tester.pump(const Duration(milliseconds: 300)); // picker opens
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.createdFrom, isNull);
  });

  testWidgets('filter sheet toggles a priority and a Last-updated preset', (
    tester,
  ) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.bySemanticsLabel('High')); // priority chip toggle
    await pickRange(tester, 'Updated', 'Today');
    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.priorities, contains(Priority.high));
    expect(repo.lastFilter!.updatedFrom, isNotNull);
    expect(repo.lastFilter!.updatedTo, isNotNull);
  });

  testWidgets('a 30-day preset then Custom… confirms the seeded range', (
    tester,
  ) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await pickRange(tester, 'Created', '30 days');
    // Custom… asks for the first and the last day, each seeded from the
    // 30-day range; confirming both returns that range.
    await pickRange(tester, 'Created', 'Custom…');
    await tester.pump(const Duration(milliseconds: 300)); // picker opens
    for (var day = 0; day < 2; day++) {
      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repo.lastFilter!.createdFrom, isNotNull);
    expect(repo.lastFilter!.createdTo, isNotNull);
  });

  testWidgets('calling Custom… off leaves the preset shown and set', (
    tester,
  ) async {
    final repo = await pumpList(tester, seed: [note('a', 'x')]);

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await pickRange(tester, 'Created', '30 days');
    await tester.pump(const Duration(milliseconds: 300));
    await pickRange(tester, 'Created', 'Custom…');
    await tester.pump(const Duration(milliseconds: 300)); // picker opens
    await tester.tap(find.text('OK')); // the first day, then give up
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(spoken('30 days'), findsOneWidget);
    expect(spoken('Custom…'), findsNothing);

    await tapApply(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.lastFilter!.createdFrom, isNotNull);
  });

  testWidgets('per-note sheet changes priority via a chip', (tester) async {
    final repo = await pumpList(tester, seed: [note('a', 'Repriortise me')]);

    await tester.tap(find.bySemanticsLabel('Quick actions'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Low')); // Medium → Low
    await tester.pump();

    expect((await repo.listNotes()).single.priority, Priority.low);
  });

  testWidgets('tapping a note opens the detail screen', (tester) async {
    await pumpList(tester, seed: [note('a', '# Open me\n\nbody')]);

    await tester.tap(find.text('Open me'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // route transition

    // The detail screen shows the note title in its app bar plus the
    // Priority/Status meta dropdowns and the editor mode toggle.
    expect(find.byTooltip('Priority'), findsOneWidget);
    expect(find.bySemanticsLabel('View'), findsOneWidget);
  });
}
