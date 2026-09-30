import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/tag.dart';
import '../../utils/category_color.dart';

/// Visible dots before the overflow pill takes over. Past three, a row of
/// circles stops reading as "a few labels" and starts reading as clutter —
/// the same ceiling `HomeNotificationStack` puts on its pile depth.
const int kMaxTagDots = 3;

const double _kDotSize = 9;

/// How far each dot slides back under the one before it. Enough to read as a
/// stack rather than a spaced-out row, not so much that a colour is hidden.
const double _kOverlap = 3;

/// A transaction's tags as overlapping coloured dots, for a list row where a
/// full row of [TagChip]s would swamp the amount.
///
/// Takes **ids**, not resolved tags, because resolving is the whole point:
/// `Transaction.tagIds` is authoritative about *which* tags a row carries,
/// while the names and colours come from the versioned config cache. An id
/// [allTags] cannot name gets a neutral placeholder dot rather than being
/// dropped — see [_dotColorFor]. Purely decorative: the row itself is already
/// the tap target, and a 9px circle could never be one.
class TagDots extends StatelessWidget {
  final List<String> tagIds;
  final List<Tag> allTags;

  /// Painted as each dot's ring so overlapping dots read as stacked discs
  /// rather than merging into one blob. Defaults to the surface the row sits
  /// on; pass the actual background where that differs.
  final Color? ringColor;

  const TagDots({
    super.key,
    required this.tagIds,
    required this.allTags,
    this.ringColor,
  });

  /// Null for an id the config can't name — see the class doc.
  Tag? _tagFor(String id) {
    for (final tag in allTags) {
      if (tag.id == id) return tag;
    }
    return null;
  }

  /// A tag we can't name is drawn in a neutral colour, never skipped.
  ///
  /// The two ways that happens are both transient and both want the same
  /// answer: the config hasn't loaded yet (cold start, or a fetch that
  /// failed), or the row is from a page fetched before the tag was deleted.
  /// Either way the honest thing on screen is "there is a label here, its
  /// colour isn't known yet" — dropping it would make a tagged transaction
  /// look untagged, which the user has no way to notice is wrong.
  Color _dotColorFor(BuildContext context, String id) {
    final tag = _tagFor(id);
    return tag == null
        ? context.nc.border
        : parseCategoryColor(tag.color, NafiaColors.brand);
  }

  /// Ordered by the config's own list rather than by the order the ids
  /// arrived in, so a row's dots don't reshuffle between fetches. Ids the
  /// config doesn't know sort last, keeping the known colours stable as
  /// tags load in.
  List<String> get _ordered {
    final wanted = tagIds.toSet();
    final known = allTags
        .where((t) => wanted.contains(t.id))
        .map((t) => t.id)
        .toList();
    final unknown = tagIds.where((id) => !known.contains(id)).toList();
    return [...known, ...unknown];
  }

  @override
  Widget build(BuildContext context) {
    if (tagIds.isEmpty) return const SizedBox.shrink();

    final ordered = _ordered;
    final shown = ordered.take(kMaxTagDots).toList();
    final overflow = ordered.length - shown.length;
    final ring = ringColor ?? context.nc.surface;

    // Named where they can be, so the row is still legible to a screen reader
    // that will never see a 9px circle.
    final label = ordered
        .map((id) => _tagFor(id)?.name)
        .whereType<String>()
        .join(', ');

    return Semantics(
      label: label.isEmpty ? null : 'Tags: $label',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // A Stack with an explicitly-sized box rather than a Row of negative
          // margins — `Container.margin` asserts non-negative, and a
          // `Transform` would overlap the paint while still reserving the full
          // un-overlapped width, leaving a gap beside it. The width here is
          // exactly what the overlapped dots occupy, so whatever sits next to
          // them lays out correctly.
          SizedBox(
            width: _kDotSize + (shown.length - 1) * (_kDotSize - _kOverlap),
            height: _kDotSize,
            child: Stack(
              children: [
                for (var i = 0; i < shown.length; i++)
                  Positioned(
                    left: i * (_kDotSize - _kOverlap),
                    child: Container(
                      width: _kDotSize,
                      height: _kDotSize,
                      decoration: BoxDecoration(
                        color: _dotColorFor(context, shown[i]),
                        shape: BoxShape.circle,
                        border: Border.all(color: ring, width: 1.2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (overflow > 0) ...[
            const SizedBox(width: 4),
            Text(
              '+$overflow',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: context.nc.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
