/// Icon-only confirmation before deleting a note.
///
/// Replaces design_system's `confirmDestructive` here because that dialog
/// paints its title, message and button labels as text. The safety contract
/// is kept: Cancel is autofocused (a reflexive Return keeps the note), Escape
/// and the barrier answer "no", and the confirm glyph wears the error colour.
library;

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Asks whether to delete a note; true only when the delete glyph is pressed.
Future<bool> confirmDeleteNote(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => const _ConfirmDeleteDialog(),
  );
  return confirmed ?? false;
}

class _ConfirmDeleteDialog extends StatelessWidget {
  const _ConfirmDeleteDialog();

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(false),
      },
      // semanticLabel is spoken when the dialog opens, in place of a body.
      child: AlertDialog(
        semanticLabel: 'This cannot be undone.',
        title: Icon(
          Icons.delete_forever,
          size: 40,
          color: error,
          semanticLabel: 'Delete note?',
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          IconButton(
            key: const ValueKey('confirm-cancel'),
            tooltip: 'cancel',
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            icon: const Icon(Icons.close, semanticLabel: 'Cancel'),
          ),
          IconButton.filled(
            key: const ValueKey('confirm-delete'),
            style: AppButton.filled(AppButtonTone.danger),
            tooltip: 'delete',
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete, semanticLabel: 'Delete'),
          ),
        ],
      ),
    );
  }
}
