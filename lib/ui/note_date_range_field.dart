/// The Created / Last-updated date-range control used by the filter sheet.
///
/// Split out of `notes_list_screen.dart` for file size. Public only because
/// Dart privacy is library-scoped and the filter sheet now lives in a
/// different file.
library;

import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Glyph for "created" (a note added), shared by the filter and sort menus.
const IconData kCreatedIcon = Icons.post_add;

/// Glyph for "last updated", shared by the filter and sort menus.
const IconData kUpdatedIcon = Icons.update;

/// A labelled date range shown as one preset menu plus a custom picker.
///
/// One-word tooltips on hover/long-press per textgate rule.
class DateRangeField extends StatelessWidget {
  /// Creates a labelled date-range control.
  const DateRangeField({
    required this.icon,
    required this.semanticLabel,
    required this.from,
    required this.to,
    required this.onChanged,
    super.key,
  });

  /// Glyph before the choice in place of a written heading.
  final IconData icon;

  /// Spoken name of the control (e.g. 'Created'), and its tooltip.
  final String semanticLabel;

  /// Start of the selected range, or null when unbounded.
  final DateTime? from;

  /// End of the selected range, or null when unbounded.
  final DateTime? to;

  /// Called with the new (from, to); either may be null to clear.
  final void Function(DateTime? from, DateTime? to) onChanged;

  bool get _hasRange => from != null || to != null;

  /// Sets a preset range of the last [days] days ending today.
  void _applyDays(int days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    onChanged(today.subtract(Duration(days: days - 1)), today);
  }

  /// Asks for the first and then the last day, each in Material's single-date
  /// picker: its range picker is under 7:1 and is cut off at 320 px.
  Future<void> _pickCustom(BuildContext context) async {
    final now = DateTime.now();
    final first = DateTime(2020);
    final last = DateTime(now.year + 1, 12, 31);
    final start = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: from ?? now,
      helpText: 'From',
    );
    if (start == null || !context.mounted) return;
    final end = await showDatePicker(
      context: context,
      firstDate: start,
      lastDate: last,
      initialDate: switch (to) {
        final end? when !end.isBefore(start) => end,
        _ => start.isAfter(now) ? start : now,
      },
      helpText: 'To',
    );
    if (end != null) onChanged(start, end);
  }

  /// Which menu entry describes the current range.
  _Preset get _current {
    if (!_hasRange) return _Preset.any;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final p in _Preset.dayPresets) {
      final days = p.days!;
      if (to == today && from == today.subtract(Duration(days: days - 1))) {
        return p;
      }
    }
    return _Preset.custom;
  }

  void _select(BuildContext context, _Preset preset) {
    switch (preset) {
      case _Preset.any:
        onChanged(null, null);
      case _Preset.custom:
        unawaited(_pickCustom(context));
      case _Preset.today || _Preset.week || _Preset.month:
        _applyDays(preset.days!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return AppMenuField<_Preset>(
      tooltip: semanticLabel,
      icon: Icon(icon),
      initialValue: current,
      items: [
        for (final preset in _Preset.values)
          DropdownMenuItem(
            value: preset,
            child: Tooltip(
              message: preset.tooltip,
              child: preset == _Preset.custom && current == preset
                  ? Text(_rangeLabel(), overflow: TextOverflow.ellipsis)
                  : preset.glyph(),
            ),
          ),
      ],
      onChanged: (preset) => _select(context, preset!),
    );
  }

  /// Compact "YYYY-MM-DD → YYYY-MM-DD" (or one-sided) summary of the range.
  String _rangeLabel() {
    String d(DateTime? t) =>
        t == null ? '…' : '${t.year}-${_two(t.month)}-${_two(t.day)}';
    return '${d(from)} → ${d(to)}';
  }

  String _two(int n) => n.toString().padLeft(2, '0');
}

/// Entries of the range menu, in display order.
enum _Preset {
  any('Any', 'any', null),
  today('Today', 'today', 1),
  week('7 days', 'week', 7),
  month('30 days', 'month', 30),
  custom('Custom…', 'custom', null);

  const _Preset(this.label, this.tooltip, this.days);

  /// Spoken name only; what is painted is [glyph].
  final String label;

  /// One word on a long press.
  final String tooltip;
  final int? days;

  /// "Any" is an infinity sign, "today" the today-calendar, a span its day
  /// count beside a range-calendar, "custom" the edit-calendar.
  Widget glyph() => Semantics(
    label: label,
    excludeSemantics: true,
    container: true,
    child: switch (this) {
      any => const Icon(Icons.all_inclusive),
      today => const Icon(Icons.today),
      custom => const Icon(Icons.edit_calendar),
      week || month => Row(
        mainAxisSize: MainAxisSize.min,
        children: [const Icon(Icons.date_range), Text(' $days')],
      ),
    },
  );

  static const List<_Preset> dayPresets = [today, week, month];
}
