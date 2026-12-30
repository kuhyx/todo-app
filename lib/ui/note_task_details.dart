import 'package:material_ui/material_ui.dart';
import 'package:todo/data/note.dart';

/// Read-only repo-task fields of [note]; empty for a plain idea.
class NoteTaskDetails extends StatelessWidget {
  /// Shows the fields [note] has set.
  const NoteTaskDetails({required this.note, super.key});

  /// The note whose task fields are shown.
  final Note note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    // A glyph per field in place of its written name (kept spoken only);
    // the values are content and stay as typed.
    final rows = [
      (icon: Icons.folder_outlined, spoken: 'Repo', value: note.repo),
      (
        icon: Icons.fact_check_outlined,
        spoken: 'Done check',
        value: note.doneCheck,
      ),
      (icon: Icons.person_outline, spoken: 'By', value: note.by),
      (icon: Icons.verified_outlined, spoken: 'Evidence', value: note.evidence),
    ].where((row) => row.value != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (:icon, :spoken, :value) in rows) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, semanticLabel: spoken),
              const SizedBox(width: 8),
              Expanded(child: Text(value!, style: theme.bodyMedium)),
            ],
          ),
        ],
      ],
    );
  }
}
