import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/roundups.dart';
import '../../utils/calendar_date.dart';
import '../animated_banner.dart';
import '../date_section_header.dart';
import '../transaction_skeletons.dart';
import 'roundup_breakdown_sheet.dart';

enum RoundUpsMenuAction { editSetup, toggleSkip, deactivate }

/// The "..." menu on the Round Ups screen — a bottom sheet, not a
/// PopupMenuButton, matching this app's sheet-driven pattern everywhere else
/// (showConfirmationSheet, the Sadaqah menu) rather than a dated dropdown.
Future<RoundUpsMenuAction?> showRoundUpsOptionsSheet(
  BuildContext context, {
  required bool skipNextCharge,
}) {
  return showModalBottomSheet<RoundUpsMenuAction>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _RoundUpsOptionsSheet(skipNextCharge: skipNextCharge),
  );
}

class _RoundUpsOptionsSheet extends StatelessWidget {
  final bool skipNextCharge;

  const _RoundUpsOptionsSheet({required this.skipNextCharge});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Round Ups Options',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Edit your setup, manage this month's charge, or turn round-ups off",
            style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
          ),
          const SizedBox(height: 20),
          _RoundUpsMenuRow(
            icon: Icons.tune_rounded,
            iconBg: context.nc.brandLight,
            iconColor: NafiaColors.brand,
            title: 'Edit Setup',
            subtitle: 'Change accounts, allocation, or payment method',
            onTap: () => Navigator.of(context).pop(RoundUpsMenuAction.editSetup),
          ),
          Divider(height: 1, color: context.nc.borderLight),
          _RoundUpsMenuRow(
            icon: skipNextCharge ? Icons.replay_rounded : Icons.pause_circle_outline_rounded,
            iconBg: context.nc.goldLight,
            iconColor: NafiaColors.gold,
            title: skipNextCharge ? 'Undo Skip Next Charge' : 'Skip Next Charge',
            subtitle: skipNextCharge
                ? 'Resume charging on the scheduled date'
                : "Skip the next charge — that month's total is forfeited",
            onTap: () => Navigator.of(context).pop(RoundUpsMenuAction.toggleSkip),
          ),
          Divider(height: 1, color: context.nc.borderLight),
          _RoundUpsMenuRow(
            icon: Icons.power_settings_new_rounded,
            iconBg: NafiaColors.negativeSurface,
            iconColor: NafiaColors.negative,
            title: 'Turn Off Round Ups',
            subtitle: 'Stop all future reminders and charges',
            onTap: () => Navigator.of(context).pop(RoundUpsMenuAction.deactivate),
          ),
        ],
      ),
    );
  }
}

class _RoundUpsMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _RoundUpsMenuRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// First-load skeleton for the Round Ups screen, matching the shape of
/// [RoundUpsLoadedView] — mirrors how the transactions tab shows
/// [TransactionSkeletonList] instead of a spinner while its first page
/// loads. History rows reuse [TransactionSkeleton] directly rather than a
/// second near-identical row skeleton.
class RoundUpsSkeleton extends StatelessWidget {
  const RoundUpsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const _PulsingBlock(height: 148, borderRadius: 24),
        const SizedBox(height: 20),
        const Row(
          children: [
            Expanded(child: _PulsingBlock(height: 62, borderRadius: 16)),
            SizedBox(width: 10),
            Expanded(child: _PulsingBlock(height: 62, borderRadius: 16)),
          ],
        ),
        const SizedBox(height: 10),
        const _PulsingBlock(height: 62, borderRadius: 16),
        const SizedBox(height: 24),
        const _PulsingBlock(height: 110, borderRadius: 16),
        const SizedBox(height: 24),
        const _PulsingBlock(height: 18, width: 170, borderRadius: 6),
        const SizedBox(height: 14),
        for (var i = 0; i < 4; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: TransactionSkeleton(),
          ),
      ],
    );
  }
}

class _PulsingBlock extends StatefulWidget {
  final double height;
  final double? width;
  final double borderRadius;

  const _PulsingBlock({required this.height, this.width, required this.borderRadius});

  @override
  State<_PulsingBlock> createState() => _PulsingBlockState();
}

class _PulsingBlockState extends State<_PulsingBlock> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (context, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            height: widget.height,
            width: widget.width ?? double.infinity,
            decoration: BoxDecoration(
              color: context.nc.borderLight,
              borderRadius: BorderRadius.circular(widget.borderRadius),
            ),
          ),
        ),
      ),
    );
  }
}

class RoundUpsLoadedView extends StatelessWidget {
  final RoundUpsOverview overview;

  const RoundUpsLoadedView({
    super.key,
    required this.overview,
  });

  @override
  Widget build(BuildContext context) {
    final selectedCount = overview.selectedAccounts.length;
    final history = overview.history;
    final transferHistory = overview.transferHistory;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: NafiaGradients.brand,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Round Ups',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Spare change from your selected accounts is collected and split across your chosen masjids or funds.',
                style: TextStyle(color: Colors.white70, height: 1.4),
              ),
              const SizedBox(height: 10),
              const Text(
                'Reminder on the 1st · Charged on the 4th of each month',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        _SkippedChargeBanner(visible: overview.skipNextCharge),
        const SizedBox(height: 16),
        _AccrualSummaryCard(overview: overview),
        const SizedBox(height: 8),
        _MetricCard(
          label: 'Selected accounts',
          value: selectedCount == 1
              ? '1 linked account'
              : '$selectedCount linked accounts',
        ),
        if (overview.isBelowMinimum) ...[
          const SizedBox(height: 8),
          _MinimumBanner(overview: overview),
        ],
        if (overview.allocations.isNotEmpty) ...[
          const SizedBox(height: 16),
          _AllocationsCard(allocations: overview.allocations),
        ],
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'Qualifying Purchases',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: context.nc.textPrimary,
              ),
            ),
            // The list resets with the month, so it has to say which month — without
            // this the reset reads as purchases having gone missing.
            if (overview.accrualPeriodStartDate != null) ...[
              const SizedBox(width: 8),
              Text(
                'since ${DateFormat('MMM d').format(overview.accrualPeriodStartDate!)}',
                style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (history.isEmpty)
          const _RoundUpsEmptyHistory()
        else
          _GroupedRoundUpsHistoryList(entries: history),
        if (transferHistory.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Transfers',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          _TransferHistoryList(entries: transferHistory),
        ],
      ],
    );
  }
}

/// Shown under the hero gradient whenever [visible] — driven by
/// [RoundUpsOverview.skipNextCharge] — is true. Content is static (doesn't
/// depend on changing data), so this is just the card wrapped in the app's
/// shared [AnimatedBanner] motion, which handles playing the entrance/exit
/// both ways and collapsing the space it occupies.
class _SkippedChargeBanner extends StatelessWidget {
  final bool visible;

  const _SkippedChargeBanner({required this.visible});

  @override
  Widget build(BuildContext context) {
    return AnimatedBanner(
      visible: visible,
      margin: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.nc.brandLight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: context.nc.surface,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.pause_circle_outline_rounded,
                color: NafiaColors.brand,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Next Charge Skipped',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    "This month's round-up won't be charged at all — your total is forfeited and next month starts from \$0. Undo anytime from the menu.",
                    style: TextStyle(fontSize: 12, color: context.nc.textSecondary, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MinimumBanner extends StatelessWidget {
  final RoundUpsOverview overview;

  const _MinimumBanner({required this.overview});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: context.nc.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "You're at ${overview.nextChargeLabel} of the ${overview.minimumTransferLabel} minimum — the rest carries over to next month.",
              style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Explains a single charge figure that was assembled from more than one currency.
///
/// Round-ups accrue in whatever currency each purchase was made in, but the charge
/// is always in one currency, converted on charge day. Shown only when there is
/// actually something to explain — a mix of currencies, or money we can't convert
/// yet — so the ordinary single-currency user never sees it.
class _AllocationsCard extends StatelessWidget {
  final List<RoundUpsAllocation> allocations;

  const _AllocationsCard({required this.allocations});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(16), boxShadow: NafiaShadows.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardLabel('Allocation'),
          const SizedBox(height: 10),
          for (final alloc in allocations)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          alloc.fundLabel,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
                        ),
                        Text(alloc.organizationName, style: TextStyle(fontSize: 12, color: context.nc.textMuted)),
                      ],
                    ),
                  ),
                  _CardValue('${alloc.percent.round()}%'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TransferHistoryList extends StatelessWidget {
  final List<RoundUpsTransferHistoryEntry> entries;

  const _TransferHistoryList({required this.entries});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(16), boxShadow: NafiaShadows.card),
      clipBehavior: Clip.hardEdge,
      child: Column(
        children: [
          for (final (i, entry) in entries.indexed) ...[
            if (i > 0) Divider(height: 1, color: context.nc.borderLight),
            _TransferHistoryTile(entry: entry),
          ],
        ],
      ),
    );
  }
}

class _TransferHistoryTile extends StatelessWidget {
  final RoundUpsTransferHistoryEntry entry;

  const _TransferHistoryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final (String label, Color color) = switch (entry.status) {
      'SUCCEEDED' => ('Sent', NafiaColors.positive),
      'FAILED' => ('Failed', NafiaColors.negative),
      'SKIPPED_BELOW_MINIMUM' => ('Below minimum', NafiaColors.warning),
      _ => (entry.status, NafiaColors.textMuted),
    };
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(friendlyIsoDate(entry.attemptedOn), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
                Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          Text(
            entry.totalLabel,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: entry.isSucceeded ? NafiaColors.positive : context.nc.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// A card for a piece of *current, real* round-up data (accumulated total,
/// next charge date, linked account count) — uses the same
/// surface+shadow treatment as the other populated cards on this screen
/// ([_AllocationsCard], [_TransferHistoryList]). Genuine empty/placeholder
/// states ([RoundUpsEmptyState], [_RoundUpsEmptyHistory]) use a bordered,
/// shadowless card instead, matching that distinction elsewhere in the app
/// (e.g. ZakatScreen's placeholder history cards).
/// Accumulated and Next charge as one card rather than two floating tiles, with a
/// divider between them and quieter value type.
///
/// The accumulated figure is the amount that will actually be **charged**, in the
/// currency the allocations settle in — not the user's reporting currency. When the
/// two differ the reporting equivalent sits underneath as an approximation, so the
/// prominent number stays the one that gets debited.
///
/// Tapping opens the per-account breakdown. The chevron only appears when there is
/// something to break down; a single-account, single-currency user gets a plain card.
/// The card typography every round-ups card shares. Defined once rather than
/// repeated per card — three copies of a TextStyle is how they drifted to 12/18,
/// 10.5/15 and 12/14 in the first place.
class _CardLabel extends StatelessWidget {
  const _CardLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          letterSpacing: 0.6,
          fontWeight: FontWeight.w700,
          color: context.nc.textMuted,
        ),
      );
}

class _CardValue extends StatelessWidget {
  const _CardValue(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: context.nc.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
}

String _formatNextCharge(DateTime? date) {
  if (date == null) return 'Not scheduled';
  return DateFormat('MMM d').format(date);
}

class _AccrualSummaryCard extends StatelessWidget {
  final RoundUpsOverview overview;

  const _AccrualSummaryCard({required this.overview});

  bool get _hasBreakdown => overview.accrualByAccount.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final reporting = overview.accumulatedReportingLabel;
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // "This month", not "Accumulated": the figure resets at the user's
                  // own month boundary now, and the old label described a pile that
                  // silently spanned however many months had gone uncharged.
                  const _CardLabel('This month'),
                  const SizedBox(height: 4),
                  // The approximation sits *beside* the figure rather than under
                  // it: on its own line it made the card taller than the ones it
                  // sits with, for a secondary number.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(child: _CardValue(overview.accumulatedLabel)),
                      if (reporting != null) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            reporting,
                            style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Container(
              width: 1,
              color: context.nc.border,
              margin: const EdgeInsets.symmetric(horizontal: 14),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _CardLabel('Next charge'),
                  const SizedBox(height: 4),
                  // The date alone was the gap: on the 2nd, "this month" is a few days
                  // of spare change while the charge on the 4th takes last month's
                  // closed book. Naming only one of the two makes the other vanish.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(child: _CardValue(_formatNextCharge(overview.nextChargeDate))),
                      // The amount waits until the month it covers has closed.
                      // Before that, every further purchase joins this charge, so
                      // a figure printed beside the date is one that will be wrong
                      // by the time it is taken.
                      if (overview.showsNextChargeAmount) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            overview.nextChargeLabel,
                            // 12px like the reporting approximation beside the
                            // accumulated figure — a secondary annotation, not a
                            // fourth label/value scale. textSecondary rather than
                            // textMuted: this is the amount coming out of their
                            // account, not a footnote.
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.nc.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            // One affordance for the whole card, not tucked against the figure.
            if (_hasBreakdown) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: context.nc.textMuted),
            ],
          ],
        ),
      ),
    );

    if (!_hasBreakdown) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showRoundUpBreakdownSheet(context, overview: overview),
      child: card,
    );
  }

}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;

  const _MetricCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardLabel(label),
          const SizedBox(height: 4),
          _CardValue(value),
        ],
      ),
    );
  }
}

class _RoundUpsEmptyHistory extends StatelessWidget {
  const _RoundUpsEmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.nc.border),
      ),
      child: Text(
        'Once tracked purchases appear, round-up history will show here.',
        style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.4),
      ),
    );
  }
}

class _GroupedRoundUpsHistoryList extends StatelessWidget {
  final List<RoundUpsHistoryEntry> entries;

  const _GroupedRoundUpsHistoryList({required this.entries});

  @override
  Widget build(BuildContext context) {
    final grouped = <Object>[];
    DateTime? lastDay;
    for (final entry in entries) {
      final date = entry.occurredAtDate;
      final day = DateTime(date.year, date.month, date.day);
      if (lastDay == null || day != lastDay) {
        grouped.add(day);
        lastDay = day;
      }
      grouped.add(entry);
    }

    return ListView.builder(
      itemCount: grouped.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) {
        final item = grouped[index];
        if (item is DateTime) {
          final label = relativeDayLabel(item, (d) => DateFormat('MMMM d').format(d));
          return DateSectionHeader(label: label, isFirst: index == 0);
        }

        final entry = item as RoundUpsHistoryEntry;
        final previous = index > 0 ? grouped[index - 1] : null;
        final next = index < grouped.length - 1 ? grouped[index + 1] : null;
        final isFirst = previous is DateTime;
        final isLast = next == null || next is DateTime;

        return Container(
          decoration: BoxDecoration(
            color: context.nc.surface,
            borderRadius: BorderRadius.vertical(
              top: isFirst ? const Radius.circular(16) : Radius.zero,
              bottom: isLast ? const Radius.circular(16) : Radius.zero,
            ),
            boxShadow: isFirst ? NafiaShadows.card : null,
          ),
          child: Column(
            children: [
              _RoundUpHistoryTile(entry: entry),
              if (!isLast)
                Divider(
                  height: 1,
                  indent: 68,
                  color: context.nc.borderLight,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RoundUpHistoryTile extends StatelessWidget {
  final RoundUpsHistoryEntry entry;

  const _RoundUpHistoryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final iconUrl = entry.categoryIconUrl;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.nc.brandLight,
              borderRadius: BorderRadius.circular(11),
            ),
            child: iconUrl != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: CachedNetworkImage(
                      imageUrl: iconUrl,
                      width: 36,
                      height: 36,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const Icon(
                        Icons.currency_exchange_rounded,
                        color: NafiaColors.brand,
                        size: 16,
                      ),
                    ),
                  )
                : const Icon(
                    Icons.currency_exchange_rounded,
                    color: NafiaColors.brand,
                    size: 16,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.merchant,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      '${entry.spentLabel} purchase',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.nc.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          entry.accountName,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '+${entry.roundUpLabel}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: NafiaColors.brand,
            ),
          ),
        ],
      ),
    );
  }
}

