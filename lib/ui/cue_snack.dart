/// Transient feedback as a glyph, not a sentence (kuhy's textgate rule).
///
/// The design system's `showToast`/`showError` paint a message; this paints
/// an icon (plus an optional number) and keeps the old sentence as the
/// spoken label only. Colour is the second channel: errors use the danger
/// hue and stay up longer, as `showError` does.
library;

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Shows [icon] (and [count], if given) in a snack bar; [spoken] is what a
/// screen reader says. Returns quietly when no `ScaffoldMessenger` is above
/// [context] (an async callback outliving its screen).
void showCue(
  BuildContext context,
  IconData icon, {
  required String spoken,
  bool error = false,
  int? count,
}) {
  showMark(
    context,
    Semantics(
      label: spoken,
      excludeSemantics: true,
      // Its own node: otherwise the label merges into the snack bar's.
      container: true,
      child: Row(
        children: [
          Icon(icon),
          if (count != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Text('$count'),
          ],
        ],
      ),
    ),
    error: error,
  );
}
