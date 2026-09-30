import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/tag.dart';
import '../../utils/category_color.dart';

/// The same curated palette the category editor uses, so a tag's colour reads
/// as part of the same system.
const kTagSwatches = [
  '#1D4ED8',
  '#C4962A',
  '#16A34A',
  '#DC2626',
  '#7C3AED',
  '#0891B2',
  '#EA580C',
  '#DB2777',
  '#0D9488',
  '#4338CA',
  '#65A30D',
  '#78716C',
];

/// The palette colour a new tag should start on: the one **fewest existing
/// tags already wear**, first in palette order on a tie.
///
/// A fixed default (the editor used `kTagSwatches.first`, the picker sent
/// nothing at all and so rendered the brand-blue fallback) means anyone who
/// never touches the colour ends up with every tag the same blue, which
/// defeats the point of a colour. Picking the least-used one instead spreads
/// them across the whole palette before any colour repeats, and it is
/// deterministic — same tags, same default — so the sheet does not reshuffle
/// on a rebuild.
///
/// A tag with no stored colour renders as brand blue ([TagChip]'s fallback),
/// so it counts against the first swatch here, matching what the user sees.
String nextTagSwatch(Iterable<Tag> existing) {
  final counts = {for (final hex in kTagSwatches) hex: 0};
  for (final tag in existing) {
    final hex = (tag.color ?? kTagSwatches.first).toUpperCase();
    if (counts.containsKey(hex)) counts[hex] = counts[hex]! + 1;
  }
  var best = kTagSwatches.first;
  for (final hex in kTagSwatches) {
    if (counts[hex]! < counts[best]!) best = hex;
  }
  return best;
}

/// One colour dot. Ringed and ticked when [selected].
class TagSwatch extends StatelessWidget {
  final String hex;
  final bool selected;
  final VoidCallback onTap;
  final double size;

  const TagSwatch({
    super.key,
    required this.hex,
    required this.selected,
    required this.onTap,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Colour $hex',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: parseCategoryColor(hex, NafiaColors.brand),
            shape: BoxShape.circle,
            border: selected
                ? Border.all(color: context.nc.textPrimary, width: 2.5)
                : null,
          ),
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: size * 0.47,
                )
              : null,
        ),
      ),
    );
  }
}

/// The whole palette as a wrapping grid of [TagSwatch]es.
class TagSwatchPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;
  final double swatchSize;

  const TagSwatchPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.swatchSize = 38,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final hex in kTagSwatches)
          TagSwatch(
            hex: hex,
            selected: selected.toUpperCase() == hex,
            size: swatchSize,
            onTap: () => onChanged(hex),
          ),
      ],
    );
  }
}
