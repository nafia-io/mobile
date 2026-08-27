import 'package:flutter/material.dart';

import '../config/theme.dart';

/// A tappable, muted-background date field that opens the platform date picker.
///
/// Extracted from the Amanah record sheet, which was the app's only date picker,
/// so the goal spend sheet reads and behaves identically rather than growing a
/// second look for the same job.
///
/// [clearable] controls the trailing affordance: a clear (×) when a date is set,
/// versus a calendar glyph. Turn it off where a date is required, so the field
/// can't be emptied back into an invalid state.
class DatePickerField extends StatelessWidget {
  final DateTime? date;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String placeholder;
  final bool clearable;

  const DatePickerField({
    super.key,
    required this.date,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.placeholder = 'yyyy-mm-dd',
    this.clearable = true,
  });

  @override
  Widget build(BuildContext context) {
    final label = date != null ? formatIsoDate(date!) : null;

    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date ?? DateTime.now(),
          firstDate: firstDate ?? DateTime(2000),
          lastDate: lastDate ?? DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label ?? placeholder,
                style: TextStyle(
                  fontSize: 15,
                  color: label != null
                      ? context.nc.textPrimary
                      : context.nc.textMuted,
                ),
              ),
            ),
            if (date != null && clearable)
              GestureDetector(
                onTap: () => onChanged(null),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: context.nc.textMuted,
                ),
              )
            else
              Icon(
                Icons.calendar_month_outlined,
                size: 16,
                color: context.nc.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

/// `yyyy-MM-dd` from a date's local parts — never via `toIso8601String()`, which
/// would shift a late-evening date into the next day through UTC.
String formatIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
