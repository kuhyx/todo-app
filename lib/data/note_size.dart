/// The one size cap of a note: 15 KB of UTF-8, todoImplementer's
/// `notesize.MAX_BYTES` (kuhy, 2026-12-04: "all notes should take no longer
/// than 15KB"). The editor refuses typing past it; `add_task` starts a new
/// repo note rather than append past it.
library;

import 'dart:convert';

/// The cap in bytes.
const int kMaxNoteBytes = 15 * 1024;

/// The UTF-8 size of [text].
int noteBytes(String text) => utf8.encode(text).length;

/// Whether [text] stays within the cap.
bool noteFits(String text) => noteBytes(text) <= kMaxNoteBytes;
