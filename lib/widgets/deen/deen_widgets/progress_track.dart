part of '../deen_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Progress track — a plain rounded bar, no Material LinearProgressIndicator
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaProgressTrack extends StatelessWidget {
  final double value;
  final Color color;
  final bool showPercent;

  const _AmanaProgressTrack({required this.value, required this.color, this.showPercent = false});

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(999)),
                  child: const SizedBox.expand(),
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showPercent) ...[
          const SizedBox(width: 8),
          Text(
            '${(v * 100).round()}%',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Completed Amanah tile — compact, minimal list treatment for the
// completed-items sheet (no progress bar, no "Paid" badge; the checkmark
// icon alone carries the completed state).
// ─────────────────────────────────────────────────────────────────────────────

class _CompletedAmanahTile extends StatelessWidget {
  final AmanahRecord record;

  const _CompletedAmanahTile({required this.record});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showAmanahActions(context, record),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.nc.borderLight),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: context.nc.positiveSurface, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: 16, color: context.nc.positive),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_counterpartyLabel(record.type)}${record.counterparty}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                  if (record.paidAt != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Completed ${DateFormat('MMM d, yyyy').format(DateTime.fromMillisecondsSinceEpoch(record.paidAt!))}',
                      style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _fmtAmount(record.amount, record.currency),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

String _amanahOptionsTitle(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:
      return 'Debt Options';
    case AmanahType.LOAN_GIVEN:
      return 'Loan Options';
    case AmanahType.PLEDGE:
      return 'Pledge Options';
  }
}

/// The "..." menu for a debt/loan row — a bottom sheet built from the same
/// icon-plate + title + subtitle rows as `showGoalOptionsSheet`, so the two
/// detail menus read identically. The rows shown depend on state: an
/// outstanding record can take a contribution or be settled; a settled one can
/// be reopened ("Unmark as Complete"). Edit and Delete are always present.
void _showAmanahActions(BuildContext context, AmanahRecord record) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (modalCtx) => Consumer(
      builder: (_, ref, __) {
        final bottom = MediaQuery.paddingOf(modalCtx).bottom;
        final isDebt = record.type == AmanahType.DEBT_OWED;
        AmanahNotifier notifier() => ref.read(amanahProvider.notifier);

        final divider = Divider(height: 1, color: modalCtx.nc.borderLight);

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ActionSheetMenuHeader(title: _amanahOptionsTitle(record.type), subtitle: record.description),
              const SizedBox(height: 16),
              if (!record.isPaid) ...[
                ActionSheetMenuRow(
                  icon: Icons.payments_outlined,
                  iconBackground: NafiaColors.gold.withValues(alpha: 0.12),
                  iconColor: NafiaColors.gold,
                  title: 'Add Contribution',
                  subtitle: isDebt ? 'Record a repayment toward this debt' : 'Record money received toward this loan',
                  onTap: () {
                    final n = notifier();
                    Navigator.of(modalCtx).pop();
                    _showContributionSheet(context, record, n);
                  },
                ),
                divider,
                ActionSheetMenuRow(
                  icon: Icons.check_circle_outline_rounded,
                  iconBackground: modalCtx.nc.positiveSurface,
                  iconColor: modalCtx.nc.positive,
                  title: 'Mark as Complete',
                  subtitle: 'Settle this in full and move it to history',
                  onTap: () {
                    final n = notifier();
                    Navigator.of(modalCtx).pop();
                    n.markPaid(record.id);
                  },
                ),
                divider,
              ] else ...[
                ActionSheetMenuRow(
                  icon: Icons.replay_rounded,
                  iconBackground: modalCtx.nc.positiveSurface,
                  iconColor: modalCtx.nc.positive,
                  title: 'Unmark as Complete',
                  subtitle: 'Move this back to outstanding',
                  onTap: () {
                    final n = notifier();
                    Navigator.of(modalCtx).pop();
                    n.markUnpaid(record.id);
                  },
                ),
                divider,
              ],
              if (isDebt && !record.isPaid) ...[
                ActionSheetMenuRow(
                  icon: Icons.flag_outlined,
                  iconBackground: GoalTone.teal.color(modalCtx).withValues(alpha: 0.12),
                  iconColor: GoalTone.teal.color(modalCtx),
                  title: record.goalId == null ? 'Pay down with a goal' : 'View goal',
                  subtitle: record.goalId == null
                      ? 'Spread it over the months to its due date'
                      : 'See the plan and what has been paid',
                  onTap: () {
                    Navigator.of(modalCtx).pop();
                    context.push(
                      record.goalId == null ? '/goals/new?amanahId=${record.id}' : '/goals/${record.goalId}',
                    );
                  },
                ),
                divider,
              ],
              ActionSheetMenuRow(
                icon: Icons.edit_outlined,
                iconBackground: NafiaColors.brand.withValues(alpha: 0.10),
                iconColor: NafiaColors.brand,
                title: 'Edit',
                subtitle: 'Change the amount, name, or due date',
                onTap: () {
                  Navigator.of(modalCtx).pop();
                  showAmanahRecordSheet(context, record: record, type: record.type);
                },
              ),
              divider,
              ActionSheetMenuRow(
                icon: Icons.delete_outline_rounded,
                iconBackground: modalCtx.nc.negativeSurface,
                iconColor: modalCtx.nc.negative,
                title: 'Delete',
                subtitle: 'Remove this record permanently',
                onTap: () async {
                  final n = notifier();
                  Navigator.of(modalCtx).pop();
                  final confirmed = await showConfirmationSheet(
                    context,
                    title: 'Delete Record',
                    body: 'Are you sure you want to delete "${record.description}"?',
                    confirmLabel: 'Delete',
                    destructive: true,
                  );
                  if (confirmed == true) n.delete(record.id);
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}

Color _cardAccentColor(BuildContext context, AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:
      return context.nc.negative;
    case AmanahType.LOAN_GIVEN:
      return context.nc.positive;
    case AmanahType.PLEDGE:
      return context.nc.warning;
  }
}

String _counterpartyLabel(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:
      return 'Owed to: ';
    case AmanahType.LOAN_GIVEN:
      return 'Owed by: ';
    case AmanahType.PLEDGE:
      return 'For: ';
  }
}

/// A single record's own figure, in its own currency — per-row native, the app
/// convention. Never the reporting currency: this row wasn't converted.
String _fmtAmount(double v, String currency) => formatAmount(v, currency);

void _showContributionSheet(BuildContext context, AmanahRecord record, AmanahNotifier notifier) {
  showContributionSheet(
    context,
    title: record.description,
    paidLine: '${_fmtAmount(record.paidAmount, record.currency)} paid of ${_fmtAmount(record.amount, record.currency)}',
    currency: record.currency,
    remaining: record.amount - record.paidAmount,
    accent: switch (record.type) {
      AmanahType.DEBT_OWED => context.nc.negative,
      AmanahType.LOAN_GIVEN => NafiaColors.brand,
      AmanahType.PLEDGE => NafiaColors.gold,
    },
    onSave: (amount, paidOn) => notifier.contribute(record.id, amount, paidOn: paidOn),
  );
}
