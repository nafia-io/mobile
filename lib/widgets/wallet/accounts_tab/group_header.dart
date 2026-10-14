part of '../accounts_tab.dart';

// ── Group header and ghost row ─────────────────────────────────────────

/// One group of the list: its name, a line saying what is in it, and its
/// subtotal — the same figure the part has in the composition card, so a group
/// and the number above it can never disagree.
class _GroupHeader extends StatelessWidget {
  final String title;
  final String meta;
  final double amount;
  final String currency;
  final bool incomplete;
  final bool negativeIsRed;
  const _GroupHeader({
    required this.title,
    required this.meta,
    required this.amount,
    required this.currency,
    this.incomplete = false,
    this.negativeIsRed = false,
  });

  @override
  Widget build(BuildContext context) {
    final red = negativeIsRed && amount < 0 && !incomplete;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: context.nc.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            incomplete ? '—' : formatAmount(amount, currency),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: red ? context.nc.negative : context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// The empty state of a group you fill yourself: a dashed slot that says what
/// goes there and adds it on tap.
class _GhostAddRow extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _GhostAddRow({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: context.nc.textMuted.withValues(alpha: 0.55),
          radius: 18,
        ),
        child: Container(
          height: 64,
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 18, color: context.nc.textSecondary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;
  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

String _bankMeta(List<_Row> rows) {
  final names = <String>[];
  for (final r in rows) {
    final n = r.connection.displayName;
    if (!names.contains(n)) names.add(n);
  }
  final count = '${rows.length} ${rows.length == 1 ? 'account' : 'accounts'}';
  if (names.isEmpty) return count;
  final shown = names.take(2).join(', ');
  return '$count · $shown${names.length > 2 ? ' +${names.length - 2}' : ''}';
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: context.nc.textMuted,
      ),
    ),
  );
}

// ── Accounts section (one GroupedCard-style container) ────────────────────────

class _AccountsSection extends StatelessWidget {
  final List<_Row> rows;
  final String referenceCurrency;
  final void Function(_Row) onOpenActions;
  final Set<String> deletingIds;

  const _AccountsSection({
    required this.rows,
    required this.referenceCurrency,
    required this.onOpenActions,
    this.deletingIds = const {},
  });

  @override
  Widget build(BuildContext context) {
    // Grouped by institution id, not by account — a bank with several linked
    // accounts (or even multiple separate connections to the same bank) gets
    // one header (icon + name) with its accounts nested below, instead of
    // repeating the same bank icon on every single row. Falls back to
    // `externalId` only when `institutionId` is unset (e.g. legacy
    // connections predating that column), so those don't collide with each
    // other. Order preserved as a `LinkedHashMap` (Dart's default `{}`), so
    // groups appear in the same order their first account did.
    final groups = <String, List<_Row>>{};
    for (final row in rows) {
      final key = row.connection.institutionId ?? row.connection.externalId;
      groups.putIfAbsent(key, () => []).add(row);
    }
    final groupEntries = groups.values.toList();
    return Container(
      width: double.infinity,
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: Column(
        children: [
          for (var g = 0; g < groupEntries.length; g++) ...[
            _InstitutionGroupHeader(
              connection: groupEntries[g].first.connection,
            ),
            for (var i = 0; i < groupEntries[g].length; i++) ...[
              groupEntries[g][i].account.accountClass == AccountClass.credit
                  ? _CreditAccountRow(
                      row: groupEntries[g][i],
                      referenceCurrency: referenceCurrency,
                      onTap: () => onOpenActions(groupEntries[g][i]),
                      isDeleting: deletingIds.contains(
                        groupEntries[g][i].account.externalId,
                      ),
                      showBankIcon: false,
                    )
                  : _CashAccountRow(
                      row: groupEntries[g][i],
                      referenceCurrency: referenceCurrency,
                      onTap: () => onOpenActions(groupEntries[g][i]),
                      isDeleting: deletingIds.contains(
                        groupEntries[g][i].account.externalId,
                      ),
                      showBankIcon: false,
                    ),
              if (i < groupEntries[g].length - 1)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: context.nc.border,
                ),
            ],
            if (g < groupEntries.length - 1)
              Divider(height: 1, color: context.nc.border)
            else
              const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

// ── Amanah section (debts and loans between people — managed in Deen) ─────────

class _AmanahSection extends StatelessWidget {
  final List<NetWorthBreakdownItem> items;
  const _AmanahSection({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            _AmanahRow(item: items[i]),
            if (i < items.length - 1)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
        ],
      ),
    );
  }
}

class _AmanahRow extends StatelessWidget {
  final NetWorthBreakdownItem item;
  const _AmanahRow({required this.item});

  @override
  Widget build(BuildContext context) {
    // Debts are already signed negative by the server; a loan someone owes you is positive.
    final accent = item.isLiability
        ? context.nc.negative
        : NafiaColors.brandViolet;
    return PressableScale(
      // Amanah is edited where it lives: the Deen tab. This screen only reflects it.
      onTap: () => openDeen(context, DeenSection.amanah),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tintFor(
                  accent,
                  isDark: Theme.of(context).brightness == Brightness.dark,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.handshake_rounded, size: 20, color: accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  if (item.subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatAmount(item.amount, item.currency),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: item.isLiability
                    ? context.nc.negative
                    : context.nc.textPrimary,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: context.nc.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
