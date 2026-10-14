import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/theme.dart';
import '../../models/bank_connection.dart';
import '../../models/insights_query.dart';
import '../../providers/insights_provider.dart';
import '../../utils/credit_card_display.dart';
import '../../utils/currency_format.dart';
import '../glass_card.dart';
import '../skeleton_text.dart';
import 'net_worth_breakdown_sheet.dart';

// ── What it's made of ─────────────────────────────────────────────────────────

/// The four parts net worth is made of, signed, each with its share of the
/// whole — and the line that says they add up to the headline above. It
/// replaces the 2×2 grid of tiles: a tile says a number, a row says a number
/// and how much of the picture it is.
///
/// Every figure comes off the one connections response the headline does, so the
/// four can never disagree with it. A share is of the *gross* (the parts'
/// magnitudes summed), since a signed total can be near zero while the parts
/// are large.
class AccountCompositionCard extends StatelessWidget {
  final ConnectionsSummary summary;

  /// How many accounts / records sit behind each part (for the caption).
  final int bankCount;
  final int liabilityCount;
  final int assetCount;
  final int amanahCount;

  const AccountCompositionCard({
    super.key,
    required this.summary,
    required this.bankCount,
    required this.liabilityCount,
    required this.assetCount,
    required this.amanahCount,
  });

  @override
  Widget build(BuildContext context) {
    final parts = <_Part>[
      _Part(
        key: 'part-bank',
        label: 'Bank accounts',
        meta: _count(bankCount, 'account'),
        value: summary.bankAccounts,
        color: context.nc.positive,
        sign: 1,
      ),
      _Part(
        key: 'part-liabilities',
        label: 'Liabilities',
        meta: _count(liabilityCount, 'account'),
        value: summary.liabilities,
        color: context.nc.negative,
        sign: -1,
      ),
      _Part(
        key: 'part-assets',
        label: 'Assets',
        meta: assetCount == 0 ? 'Nothing added yet' : _count(assetCount, 'asset'),
        value: summary.manualAssets,
        color: NafiaColors.gold,
        sign: 1,
      ),
      _Part(
        key: 'part-amanah',
        label: 'Amanah',
        meta: amanahCount == 0
            ? 'From Deen'
            : '${_count(amanahCount, 'record')} · from Deen',
        // Already signed: more owed to you is positive, more owed by you negative.
        value: summary.amanah.abs(),
        color: NafiaColors.brandViolet,
        sign: summary.amanah < 0 ? -1 : 1,
      ),
    ];
    final gross = parts.fold<double>(0, (sum, p) => sum + p.value);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showNetWorthBreakdownSheet(context),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: glassSurfaceDecoration(context, radius: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'What it’s made of',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                Text(
                  'Breakdown',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.brand,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: NafiaColors.brand,
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < parts.length; i++) ...[
              if (i > 0) const SizedBox(height: 16),
              _PartRow(
                part: parts[i],
                currency: summary.currency,
                share: gross <= 0 ? 0 : parts[i].value / gross,
                incomplete: summary.incomplete,
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Together they make your net worth: bank accounts + assets + '
              'Amanah − liabilities',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: context.nc.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _count(int n, String noun) =>
      '$n ${n == 1 ? noun : '${noun}s'}';
}

class _Part {
  final String key;
  final String label;
  final String meta;
  final double value;
  final Color color;
  final int sign;
  const _Part({
    required this.key,
    required this.label,
    required this.meta,
    required this.value,
    required this.color,
    required this.sign,
  });
}

class _PartRow extends StatelessWidget {
  final _Part part;
  final String currency;
  final double share;
  final bool incomplete;
  const _PartRow({
    required this.part,
    required this.currency,
    required this.share,
    required this.incomplete,
  });

  @override
  Widget build(BuildContext context) {
    final zero = part.value == 0;
    final amount = incomplete
        ? '—'
        : zero
        ? formatAmount(0, currency)
        : '${part.sign < 0 ? '-' : '+'}${formatAmount(part.value, currency)}';
    final amountColor = zero || incomplete
        ? context.nc.textPrimary
        : (part.sign < 0 ? context.nc.negative : context.nc.positive);
    return Column(
      key: ValueKey(part.key),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: part.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 3,
              child: Text(
                part.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Text(
                part.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
              ),
            ),
            Text(
              amount,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: amountColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // The track and the share on it. A part that is more than nothing gets
        // at least a sliver so it never reads as absent.
        LayoutBuilder(
          builder: (context, c) {
            final fraction = incomplete || zero
                ? 0.0
                : share.clamp(0.0, 1.0);
            final width = fraction == 0
                ? 0.0
                : (c.maxWidth * fraction).clamp(4.0, c.maxWidth);
            return Container(
              height: 6,
              width: double.infinity,
              decoration: BoxDecoration(
                color: context.nc.muted,
                borderRadius: BorderRadius.circular(3),
              ),
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                width: width,
                decoration: BoxDecoration(
                  color: part.color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ── Cash runway and card use ──────────────────────────────────────────────────

/// How many months the cash covers at last month's spending — the usual
/// "liquid cash ÷ monthly expenses" runway. Null when there is nothing honest
/// to divide by (no spending recorded yet).
double? cashRunwayMonths({required double cash, required double monthlySpend}) {
  if (monthlySpend <= 0) return null;
  return (cash <= 0 ? 0 : cash) / monthlySpend;
}

/// The share of the cards' combined limit that is in use, over the cards that
/// report a limit in the reporting currency; null when there are none.
({double utilization, double owed, double limit})? cardUse({
  required Iterable<ConnectionAccount> accounts,
  required String currency,
}) {
  var owed = 0.0;
  var limit = 0.0;
  for (final a in accounts) {
    final l = a.creditLimit;
    final b = a.currentBalance;
    if (l == null || l <= 0 || b == null) continue;
    // A card in another currency cannot be added to these without a rate the
    // screen does not hold; leaving it out is honest, adding it is not.
    final code = a.currencyCode;
    if (code != null && code.toUpperCase() != currency.toUpperCase()) continue;
    owed += b < 0 ? 0 : b;
    limit += l;
  }
  if (limit <= 0) return null;
  return (utilization: owed / limit, owed: owed, limit: limit);
}

/// The two small reads under the composition card: cash runway and card use.
/// Each is one number and one bar, not a chart — the screen already has one.
/// A read that has nothing to say (no cash figure from an older server, no card
/// with a limit) is left out, and the other takes the whole row.
class AccountInsightTiles extends ConsumerWidget {
  final ConnectionsSummary summary;
  final List<ConnectionAccount> creditAccounts;
  const AccountInsightTiles({
    super.key,
    required this.summary,
    required this.creditAccounts,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cash = summary.cashAccounts;
    final use = cardUse(accounts: creditAccounts, currency: summary.currency);
    final tiles = <Widget>[
      if (cash != null) _RunwayTile(cash: cash, currency: summary.currency),
      if (use != null)
        _CardUseTile(
          utilization: use.utilization,
          owed: use.owed,
          limit: use.limit,
          currency: summary.currency,
        ),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }
}

class _RunwayTile extends ConsumerWidget {
  final double cash;
  final String currency;
  const _RunwayTile({required this.cash, required this.currency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    // Last month's spending: the latest *closed* month, so it is not a figure
    // still being added to (the snapshot's "previous" for this month).
    final snapshot = ref.watch(
      monthlySnapshotProvider(InsightsQuery(month: DateTime(now.year, now.month))),
    );
    final spend = snapshot.value?.previous;
    final loading = snapshot.isLoading && !snapshot.hasValue;
    final known = spend != null && !spend.incomplete && spend.expenses > 0;
    final months = known
        ? cashRunwayMonths(cash: cash, monthlySpend: spend.expenses)
        : null;

    final Color tone;
    if (months == null) {
      tone = context.nc.textMuted;
    } else if (months < 1) {
      tone = context.nc.negative;
    } else if (months < 3) {
      tone = context.nc.warning;
    } else {
      tone = context.nc.positive;
    }
    final figure = months == null
        ? '—'
        : months >= 12
        ? '12+'
        : months.toStringAsFixed(months < 10 ? 1 : 0);
    final caption = months == null
        ? (loading
              ? ' '
              : 'Needs a month of spending to work out')
        : months < 1
        ? 'Chequing & savings cover about ${(months * 30).round()} days of spending'
        : 'Chequing & savings cover about '
              '${months.toStringAsFixed(months < 10 ? 1 : 0)} months of spending';

    return _InsightTile(
      key: const ValueKey('tile-runway'),
      icon: Icons.schedule_rounded,
      iconColor: const Color(0xFF0D9488),
      label: 'Cash runway',
      figure: loading
          ? SkeletonText(
              style: NafiaNumberText.style(fontSize: 24),
              sample: '0.0',
              widthFactor: 0.9,
            )
          : Text(
              figure,
              style: NafiaNumberText.style(
                fontSize: 24,
                letterSpacing: -0.4,
                color: context.nc.textPrimary,
              ),
            ),
      unit: 'months',
      // Six months fills the bar; three is the usual floor, marked.
      fill: months == null ? 0 : (months / 6).clamp(0.0, 1.0),
      mark: 0.5,
      barColor: tone,
      caption: caption,
    );
  }
}

class _CardUseTile extends StatelessWidget {
  final double utilization;
  final double owed;
  final double limit;
  final String currency;
  const _CardUseTile({
    required this.utilization,
    required this.owed,
    required this.limit,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final band = utilizationBandFor(utilization);
    final tone = switch (band) {
      CreditUtilizationBand.healthy => context.nc.positive,
      CreditUtilizationBand.moderate => context.nc.warning,
      CreditUtilizationBand.high => context.nc.negative,
    };
    return _InsightTile(
      key: const ValueKey('tile-card-use'),
      icon: Icons.speed_rounded,
      iconColor: NafiaColors.brandViolet,
      label: 'Card use',
      figure: Text(
        '${(utilization * 100).round()}%',
        style: NafiaNumberText.style(
          fontSize: 24,
          letterSpacing: -0.4,
          color: context.nc.textPrimary,
        ),
      ),
      unit: 'of limit',
      fill: utilization.clamp(0.0, 1.0),
      mark: 0.30,
      barColor: tone,
      caption:
          '${formatAmount(owed, currency, decimalDigits: 0)} of '
          '${formatAmount(limit, currency, decimalDigits: 0)} · aim under 30%',
    );
  }
}

class _InsightTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Widget figure;
  final String unit;
  final double fill;
  final double mark;
  final Color barColor;
  final String caption;
  const _InsightTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.figure,
    required this.unit,
    required this.fill,
    required this.mark,
    required this.barColor,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 15, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: context.nc.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: figure),
              const SizedBox(width: 5),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    unit,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // No LayoutBuilder: the tiles sit in an IntrinsicHeight (so the two
          // match in height), which cannot measure one.
          SizedBox(
            height: 10,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 2,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: context.nc.muted,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (fill > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 2,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: fill.clamp(0.02, 1.0),
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: Align(
                    alignment: Alignment(mark * 2 - 1, 0),
                    child: Container(
                      width: 2,
                      height: 10,
                      color: context.nc.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            caption,
            style: TextStyle(
              fontSize: 11,
              height: 1.35,
              color: context.nc.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
