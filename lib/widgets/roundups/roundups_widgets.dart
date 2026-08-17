import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/roundups.dart';

enum RoundUpsMenuAction { toggleSkip, deactivate }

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
            "Manage this month's charge or turn round-ups off",
            style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
          ),
          const SizedBox(height: 20),
          _RoundUpsMenuRow(
            icon: skipNextCharge ? Icons.replay_rounded : Icons.pause_circle_outline_rounded,
            iconBg: context.nc.goldLight,
            iconColor: NafiaColors.gold,
            title: skipNextCharge ? 'Undo Skip Next Charge' : 'Skip Next Charge',
            subtitle: skipNextCharge
                ? 'Resume charging on the scheduled date'
                : "Don't charge this month — total carries over",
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

class RoundUpsLoadedView extends StatelessWidget {
  final RoundUpsOverview overview;
  final VoidCallback onEditSetupTap;

  const RoundUpsLoadedView({
    super.key,
    required this.overview,
    required this.onEditSetupTap,
  });

  String _formatNextCharge(DateTime? date) {
    if (date == null) return 'Not scheduled';
    return DateFormat('MMM d').format(date);
  }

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
            gradient: const LinearGradient(
              colors: [Color(0xFF059669), Color(0xFF0D9488)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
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
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'Accumulated',
                value: overview.accumulatedLabel,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricCard(
                label: 'Next charge',
                value: _formatNextCharge(overview.nextChargeDate),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MetricCard(
          label: 'Selected accounts',
          value: selectedCount == 1
              ? '1 linked account'
              : '$selectedCount linked accounts',
        ),
        if (overview.isBelowMinimum) ...[
          const SizedBox(height: 10),
          _MinimumBanner(overview: overview),
        ],
        if (overview.allocations.isNotEmpty) ...[
          const SizedBox(height: 24),
          _AllocationsCard(allocations: overview.allocations),
        ],
        const SizedBox(height: 24),
        Text(
          'History',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        if (history.isEmpty)
          const _RoundUpsEmptyHistory()
        else
          _GroupedRoundUpsHistoryList(entries: history),
        if (transferHistory.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Transfers',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _TransferHistoryList(entries: transferHistory),
        ],
        const SizedBox(height: 28),
        _EditSetupButton(onTap: onEditSetupTap),
      ],
    );
  }
}

/// The single, explicit entry point for changing accounts/allocation/payment
/// — replaces the old pattern of tapping a chevron on individual cards, which
/// buried the "you can edit this" affordance in two different places.
class _EditSetupButton extends StatelessWidget {
  final VoidCallback onTap;

  const _EditSetupButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: NafiaGradients.brand,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: const Center(
              child: Text(
                'Edit Setup',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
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
              "You're at ${overview.accumulatedLabel} of the ${overview.minimumTransferLabel} minimum — the rest carries over to next month.",
              style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllocationsCard extends StatelessWidget {
  final List<RoundUpsAllocation> allocations;

  const _AllocationsCard({required this.allocations});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(16), boxShadow: NafiaShadows.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Allocation', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.nc.textSecondary)),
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
                        Text(alloc.fundLabel, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
                        Text(alloc.organizationName, style: TextStyle(fontSize: 12, color: context.nc.textMuted)),
                      ],
                    ),
                  ),
                  Text(
                    '${alloc.percent.round()}%',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.nc.textPrimary),
                  ),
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
                Text(entry.attemptedOn, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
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
class _MetricCard extends StatelessWidget {
  final String label;
  final String value;

  const _MetricCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: context.nc.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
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
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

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
          final label = item == today
              ? 'Today'
              : item == yesterday
              ? 'Yesterday'
              : DateFormat('MMMM d').format(item);
          return Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.nc.textMuted,
              ),
            ),
          );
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
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.currency_exchange_rounded,
              color: Color(0xFF047857),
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
                    Container(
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
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            '+${entry.roundUpLabel}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Color(0xFF047857),
            ),
          ),
        ],
      ),
    );
  }
}

