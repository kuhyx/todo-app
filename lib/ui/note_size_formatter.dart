/// Refuses an edit that would grow the whole note past [kMaxNoteBytes].
library;

import 'package:flutter/services.dart';

import 'package:todo/data/note_size.dart';

/// Guards one field of a note. [whole] is the note's assembled text before the
/// edit (the field is one part of it in the guided stepper, all of it in raw).
/// Shrinking is always allowed, so a note already over the cap can be cut.
class NoteSizeFormatter extends TextInputFormatter {
  /// Guards against the note [whole] returns; [onRefused] fires on a refusal.
  NoteSizeFormatter(this.whole, {this.onRefused});

  /// The note's whole text as it stands.
  final String Function() whole;

  /// Called when an edit is refused (a cue for the user).
  final void Function()? onRefused;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final grown = noteBytes(newValue.text) - noteBytes(oldValue.text);
    if (grown <= 0) return newValue;
    if (noteBytes(whole()) + grown <= kMaxNoteBytes) return newValue;
    onRefused?.call();
    return oldValue;
  }
}
