import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// Picks a calendar year, in the month picker's sheet: the same handle, the same rounded cells and
/// brand-filled selection, so the two filters read as one family.
///
/// Years run from [firstYear] (the first year the app existed) to [lastYear]; a year after the
/// current one is shown disabled rather than hidden, so the range doesn't change under the donor's
/// thumb on 1 January. Resolves to the chosen year, or null when dismissed.
Future<int?> showYearPicker(
  BuildContext context, {
  required int selected,
  required int firstYear,
  required int lastYear,
  String title = 'Tax year',
  DateTime? now,
}) {
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    backgroundColor: context.nc.surface,
    builder: (ctx) => _YearPickerSheet(
      selected: selected,
      firstYear: firstYear,
      lastYear: lastYear,
      title: title,
      currentYear: (now ?? DateTime.now()).year,
    ),
  );
}

class _YearPickerSheet extends StatelessWidget {
  final int selected;
  final int firstYear;
  final int lastYear;
  final String title;
  final int currentYear;

  const _YearPickerSheet({
    required this.selected,
    required this.firstYear,
    required this.lastYear,
    required this.title,
    required this.currentYear,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final years = [for (var y = firstYear; y <= lastYear; y++) y];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: nc.borderLight, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: nc.textPrimary, letterSpacing: -0.3),
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 2.2,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: years.length,
              itemBuilder: (ctx, i) {
                final y = years[i];
                final isSelected = y == selected;
                final isFuture = y > currentYear;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  enabled: !isFuture,
                  label: 'Year $y',
                  excludeSemantics: true,
                  child: GestureDetector(
                    key: Key('year-option-$y'),
                    onTap: isFuture ? null : () => Navigator.of(ctx).pop(y),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? NafiaColors.brand : nc.scaffold,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$y',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected ? Colors.white : (isFuture ? nc.textMuted : nc.textPrimary),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
