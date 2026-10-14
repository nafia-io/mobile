part of '../roundups_widgets.dart';

/// The split, then each fund with its share and roughly what it gets this month.
class _FundsCard extends StatelessWidget {
  final RoundUpsOverview overview;
  const _FundsCard({required this.overview});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final o = overview;
    final shares = [
      for (final (i, a) in o.allocations.indexed)
        AllocationEntry(
          fundId: a.fundId,
          label: a.fundLabel,
          sublabel: a.organizationName,
          organizationId: a.organizationId,
          percent: a.percent,
          taxReceipts: a.taxReceipts,
          color: kAllocationColors[i % kAllocationColors.length],
        ),
    ];
    return CreateCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AllocationBar(shares: shares, height: 8),
          const SizedBox(height: 6),
          for (final (i, s) in shares.indexed) ...[
            if (i > 0) Divider(height: 1, color: nc.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  MasjidLogo.named(
                    id: s.organizationId ?? s.fundId,
                    name: s.sublabel ?? s.label,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: s.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                s.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: nc.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          s.sublabel ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: nc.textSecondary,
                          ),
                        ),
                        if (s.taxReceipts != null) ...[
                          const SizedBox(height: 6),
                          TaxReceiptBadge.compact(info: s.taxReceipts),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${s.percent.round()}%',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: nc.textPrimary,
                        ),
                      ),
                      if (o.accumulatedTotalCents > 0)
                        Text(
                          '≈ ${formatMinorUnits((o.accumulatedTotalCents * s.percent / 100).round(), o.currency)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: nc.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountPill extends StatelessWidget {
  final RoundUpsConnectedAccount account;
  const _AccountPill({required this.account});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: nc.brandLight,
              shape: BoxShape.circle,
            ),
            child: Text(
              account.name.isEmpty
                  ? '?'
                  : account.name.characters.first.toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: nc.brandAccent,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            roundUpAccountLabel(account),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// This month's round-ups in one card, grouped by day.
class _PurchasesCard extends StatelessWidget {
  final List<RoundUpsHistoryEntry> entries;
  const _PurchasesCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final children = <Widget>[];
    DateTime? lastDay;
    for (final e in entries) {
      final d = e.occurredAtDate;
      final day = DateTime(d.year, d.month, d.day);
      if (day != lastDay) {
        lastDay = day;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
            child: Text(
              relativeDayLabel(
                day,
                (x) => DateFormat('MMMM d').format(x),
              ).toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: nc.textMuted,
              ),
            ),
          ),
        );
      }
      children.add(_PurchaseRow(entry: e));
    }
    return CreateCard(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(children: children),
    );
  }
}

class _PurchaseRow extends StatelessWidget {
  final RoundUpsHistoryEntry entry;
  const _PurchaseRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final url = merchantLogoUrl(entry.categoryIconUrl);
    final initial = Text(
      entry.merchant.isEmpty
          ? '?'
          : entry.merchant.characters.first.toUpperCase(),
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: nc.textSecondary,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: nc.muted,
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: url == null
                ? initial
                : CachedNetworkImage(
                    imageUrl: url,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => initial,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
                Text(
                  '${entry.spentLabel} · ${entry.accountName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: nc.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '+${entry.roundUpLabel}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: nc.brandAccent,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChargesCard extends StatelessWidget {
  final List<RoundUpsTransferHistoryEntry> entries;
  const _ChargesCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return CreateCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, e) in entries.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 62, color: nc.border),
            _ChargeRow(entry: e),
          ],
        ],
      ),
    );
  }
}

class _ChargeRow extends StatelessWidget {
  final RoundUpsTransferHistoryEntry entry;
  const _ChargeRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final s = roundUpChargeSummary(entry);
    final (IconData icon, Color fg, Color bg) = switch (s.kind) {
      RoundUpChargeKind.sent => (
        Icons.check_rounded,
        nc.positive,
        nc.positiveSurface,
      ),
      RoundUpChargeKind.carriedOver => (
        Icons.schedule_rounded,
        nc.brandAccent,
        nc.brandLight,
      ),
      RoundUpChargeKind.failed => (
        Icons.error_outline_rounded,
        nc.warning,
        nc.warningSurface,
      ),
      _ => (Icons.pause_rounded, nc.textSecondary, nc.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.month,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
                Text(
                  s.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: nc.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                entry.totalLabel,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: s.kind == RoundUpChargeKind.sent
                      ? nc.textPrimary
                      : nc.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  s.chip,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
