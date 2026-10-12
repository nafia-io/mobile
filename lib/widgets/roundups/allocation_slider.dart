import '../../models/tax_receipt.dart';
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

  /// The masjid's name.
  final String? sublabel;
  final int? organizationId;
  final String? logoUrl;
  final double percent;
  final Color color;

  /// Whether this fund's charity gives tax receipts, and for which country.
  final TaxReceiptInfo? taxReceipts;

  const AllocationEntry({
    required this.fundId,
    required this.label,
    this.sublabel,
    this.organizationId,
    this.logoUrl,
    required this.percent,
    required this.color,
    this.taxReceipts,
  });

  AllocationEntry copyWith({double? percent, Color? color}) => AllocationEntry(
    fundId: fundId,
    label: label,
    sublabel: sublabel,
    organizationId: organizationId,
    logoUrl: logoUrl,
    percent: percent ?? this.percent,
    color: color ?? this.color,
    taxReceipts: taxReceipts,
  );
}

/// Pure allocation math for the round-ups split, unit-tested without a widget tree.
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

  /// Every fund at an equal share, rounding drift on the first.
  static List<AllocationEntry> splitEvenly(List<AllocationEntry> entries) {
    if (entries.isEmpty) return entries;
    final share = 100.0 / entries.length;
    final updated = [for (final e in entries) e.copyWith(percent: share)];
    final drift = 100.0 - updated.fold<double>(0, (sum, e) => sum + e.percent);
    updated[0] = updated[0].copyWith(percent: updated[0].percent + drift);
    return updated;
  }

  /// One step of the − / + stepper: to the next multiple of [step] in that direction, never past
  /// what is unallocated and never below zero.
  static List<AllocationEntry> nudge(
    List<AllocationEntry> entries,
    int fundId, {
    required bool up,
    double step = 5,
  }) {
    final current = entries.firstWhere((e) => e.fundId == fundId).percent;
    final target = up
        ? ((current + _epsilon) / step).floor() * step + step
        : ((current - _epsilon) / step).ceil() * step - step;
    return adjustSingle(entries, fundId, target);
  }
}
