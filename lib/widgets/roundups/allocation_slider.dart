import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// Brand-consistent palette for up to 3 allocation segments — assigned by
/// position, not by fund identity, so colors stay stable as funds are
/// reordered but simply cycle if a caller ever passes more than 3 entries.
const List<Color> kAllocationColors = [
  NafiaColors.brand,
  NafiaColors.gold,
  NafiaColors.positive,
];

class AllocationEntry {
  final int fundId;
  final String label;
  final String? sublabel;
  final double percent;
  final Color color;

  const AllocationEntry({
    required this.fundId,
    required this.label,
    this.sublabel,
    required this.percent,
    required this.color,
  });

  AllocationEntry copyWith({double? percent}) => AllocationEntry(
    fundId: fundId,
    label: label,
    sublabel: sublabel,
    percent: percent ?? this.percent,
    color: color,
  );
}

/// Pure allocation math for [AllocationSlider], factored out so it can be
/// unit-tested without pumping a widget tree.
///
/// Adjusting one fund never silently reallocates the others — with 3 funds
/// set precisely, nudging one shouldn't fight the other two. Instead, the
/// gap between what's allocated and 100% is tracked as an explicit
/// "unallocated" pool: increasing a fund draws only from that pool,
/// decreasing one only grows it. The caller is expected to block proceeding
/// until [unallocated] reaches zero (see [isFullyAllocated]).
abstract final class AllocationMath {
  static const double _epsilon = 0.01;

  /// The share of 100% not yet assigned to any fund.
  static double unallocated(List<AllocationEntry> entries) {
    final raw = 100.0 - entries.fold<double>(0, (sum, e) => sum + e.percent);
    return raw.abs() < _epsilon ? 0.0 : raw.clamp(0.0, 100.0);
  }

  static bool isFullyAllocated(List<AllocationEntry> entries) =>
      unallocated(entries) < _epsilon;

  /// Sets the fund matching [fundId] to [newPercent], clamped between 0 and
  /// its current percent plus whatever's currently unallocated (i.e. it can
  /// grow by drawing on the unallocated pool, but never at another fund's
  /// expense). Every other entry is left untouched.
  static List<AllocationEntry> adjustSingle(
    List<AllocationEntry> entries,
    int fundId,
    double newPercent,
  ) {
    final othersSum = entries
        .where((e) => e.fundId != fundId)
        .fold<double>(0, (sum, e) => sum + e.percent);
    final maxForTarget = (100.0 - othersSum).clamp(0.0, 100.0);
    final clamped = newPercent.clamp(0.0, maxForTarget);
    return entries
        .map((e) => e.fundId == fundId ? e.copyWith(percent: clamped) : e)
        .toList();
  }

  /// Removes the entry matching [fundId]. Its percentage simply becomes
  /// unallocated rather than being redistributed — consistent with
  /// [adjustSingle] never touching a fund the user didn't drag.
  static List<AllocationEntry> remove(
    List<AllocationEntry> entries,
    int fundId,
  ) => entries.where((e) => e.fundId != fundId).toList();

  /// Appends [newEntry] and rebalances everyone to an equal split — the
  /// simplest, most predictable default when a fund is first added, and easy
  /// for the user to then adjust from there.
  static List<AllocationEntry> addWithEqualSplit(
    List<AllocationEntry> entries,
    AllocationEntry newEntry,
  ) {
    final combined = [...entries, newEntry];
    final equalShare = 100.0 / combined.length;
    final updated = combined
        .map((e) => e.copyWith(percent: equalShare))
        .toList();
    final drift = 100.0 - updated.fold<double>(0, (sum, e) => sum + e.percent);
    if (drift.abs() > 0.0001) {
      updated[0] = updated[0].copyWith(percent: updated[0].percent + drift);
    }
    return updated;
  }
}

/// A slim, read-only bar summarizing all entries at a glance, plus a trailing
/// grey segment for whatever's still unallocated — no drag handles, so
/// there's no ambiguity about what's interactive. The actual controls are
/// each fund's own labeled slider below.
class _AllocationSummaryBar extends StatelessWidget {
  final List<AllocationEntry> entries;
  final double unallocatedPercent;

  const _AllocationSummaryBar({
    required this.entries,
    required this.unallocatedPercent,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            for (final entry in entries)
              Expanded(
                flex: (entry.percent * 100).round().clamp(1, 1000000),
                child: ColoredBox(color: entry.color),
              ),
            if (unallocatedPercent > 0.01)
              Expanded(
                flex: (unallocatedPercent * 100).round().clamp(1, 1000000),
                child: ColoredBox(color: context.nc.border),
              ),
          ],
        ),
      ),
    );
  }
}

/// Always rendered at a fixed height — never shown/hidden — so reaching full
/// allocation doesn't shift the fund rows below it. Only the icon, color, and
/// message swap between "still some left" and "fully allocated".
class _UnallocatedBanner extends StatelessWidget {
  final double percent;

  const _UnallocatedBanner({required this.percent});

  @override
  Widget build(BuildContext context) {
    final complete = percent <= 0.01;
    final color = complete ? context.nc.positive : context.nc.warning;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            complete
                ? Icons.check_circle_rounded
                : Icons.pie_chart_outline_rounded,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              complete
                  ? 'Fully allocated'
                  : '${percent.round()}% unallocated — drag a slider up to assign it',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A summary bar up top (with a grey "unallocated" segment), then one card
/// per fund — each with a color swatch, name, live percentage, remove
/// button, and its own labeled slider. Dragging a fund's slider only ever
/// moves that fund's share against the unallocated pool, never another
/// fund's — so setting 3 specific percentages doesn't fight itself.
class AllocationSlider extends StatelessWidget {
  final List<AllocationEntry> entries;
  final ValueChanged<List<AllocationEntry>> onChanged;

  const AllocationSlider({
    super.key,
    required this.entries,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final unallocated = AllocationMath.unallocated(entries);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AllocationSummaryBar(
          entries: entries,
          unallocatedPercent: unallocated,
        ),
        _UnallocatedBanner(percent: unallocated),
        const SizedBox(height: 12),
        for (final entry in entries)
          Padding(
            padding: EdgeInsets.only(bottom: entry == entries.last ? 0 : 8),
            child: _AllocationFundControl(
              key: ValueKey(entry.fundId),
              entry: entry,
              onChanged: (value) => onChanged(
                AllocationMath.adjustSingle(entries, entry.fundId, value),
              ),
              onRemove: entries.length > 1
                  ? () =>
                        onChanged(AllocationMath.remove(entries, entry.fundId))
                  : null,
            ),
          ),
      ],
    );
  }
}

class _AllocationFundControl extends StatelessWidget {
  final AllocationEntry entry;
  final ValueChanged<double> onChanged;
  final VoidCallback? onRemove;

  const _AllocationFundControl({
    super.key,
    required this.entry,
    required this.onChanged,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: entry.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (entry.sublabel != null)
                    Text(
                      entry.sublabel!,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Text(
              '${entry.percent.round()}%',
              style: NafiaNumberText.style(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: context.nc.textPrimary,
              ),
            ),
            if (onRemove != null)
              SizedBox(
                width: 40,
                height: 40,
                child: IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: context.nc.textMuted,
                  ),
                  onPressed: onRemove,
                  padding: EdgeInsets.zero,
                ),
              ),
          ],
        ),
        SizedBox(
          height: 26,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: entry.color,
              inactiveTrackColor: entry.color.withValues(alpha: 0.18),
              thumbColor: entry.color,
              overlayColor: entry.color.withValues(alpha: 0.14),
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              // min/max are always the full 0-100 scale, never the fund's
              // current cap — so every slider's track represents the same
              // fixed range and visually compares directly across funds.
              // AllocationMath.adjustSingle (not Slider.max) is what actually
              // stops the thumb from passing another fund's reserved share:
              // it clamps the returned value, so on rebuild the controlled
              // `value` below never exceeds the cap, no matter how far the
              // drag gesture itself continues.
              value: entry.percent.clamp(0.0, 100.0),
              min: 0,
              max: 100,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
