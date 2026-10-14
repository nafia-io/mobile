part of '../deen_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Overview card — the aggregate figures, kept above the paged list
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaOverview extends StatelessWidget {
  final AmanaSubTab subTab;
  final List<AmanahRecord> active;
  final int settledCount;
  final String fallbackCurrency;
  final VoidCallback? onViewSettled;

  const _AmanaOverview({
    required this.subTab,
    required this.active,
    required this.settledCount,
    required this.fallbackCurrency,
    required this.onViewSettled,
  });

  @override
  Widget build(BuildContext context) {
    final isDebt = subTab == AmanaSubTab.debtsOwed;
    final accent = isDebt ? context.nc.negative : context.nc.positive;

    // Totals sum the server's *converted* figures (per-row native, converted
    // totals). If any active row couldn't be converted the sum would silently
    // understate, so the headline blanks to "—" — the rule budgets and goals
    // follow.
    final incomplete = active.any((r) => r.incomplete);
    final reportingCurrency = active.isNotEmpty ? active.first.reportingCurrency : fallbackCurrency;

    var outstanding = 0.0;
    var original = 0.0;
    var settledAmt = 0.0;
    for (final r in active) {
      final amt = r.reportingAmount ?? 0;
      final paid = r.reportingPaidAmount ?? 0;
      original += amt;
      outstanding += (amt - paid).clamp(0.0, double.maxFinite);
      settledAmt += paid.clamp(0.0, amt);
    }
    final cleared = original > 0 ? (settledAmt / original).clamp(0.0, 1.0) : 0.0;

    final headline = incomplete ? '—' : formatAmount(outstanding, reportingCurrency);
    final label = isDebt ? 'You still owe' : 'Still owed to you';
    final paidWord = isDebt ? 'repaid' : 'received';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Tag(text: isDebt ? 'DEBTS' : 'LOANS', color: accent),
              const Spacer(),
              if (onViewSettled != null) _SettledButton(count: settledCount, onTap: onViewSettled!),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.nc.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            headline,
            style: NafiaNumberText.style(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 14),
          _AmanaProgressTrack(
            value: incomplete ? 0 : cleared,
            color: accent,
            showPercent: !incomplete && active.isNotEmpty,
          ),
          const SizedBox(height: 10),
          Text(
            _caption(incomplete, reportingCurrency, original, settledAmt, paidWord),
            style: TextStyle(fontSize: 12, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }

  String _caption(bool incomplete, String currency, double original, double settledAmt, String paidWord) {
    final count = active.length;
    if (count == 0) return 'Nothing outstanding';
    if (incomplete) {
      return '$count active · some amounts are in a currency we can\'t convert yet';
    }
    return '$count active · ${formatAmount(settledAmt, currency)} $paidWord of '
        '${formatAmount(original, currency)}';
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: color),
      ),
    );
  }
}

class _SettledButton extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _SettledButton({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 14, color: context.nc.positive),
            const SizedBox(width: 5),
            Text(
              '$count settled',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.nc.textSecondary),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: context.nc.textMuted),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: context.nc.textMuted),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Amana card — a debt or loan row. No coloured spine; a tinted leading
// avatar carries the debt/loan direction instead.
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaCard extends ConsumerWidget {
  final AmanahRecord record;

  const _AmanaCard({required this.record});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDebt = record.type == AmanahType.DEBT_OWED;
    final accent = _cardAccentColor(context, record.type);
    final partly = record.paidAmount > 0;
    final remaining = (record.amount - record.paidAmount).clamp(0.0, record.amount);
    final due = _dueStatus(record.dueDate);
    final notes = record.notes?.trim();

    return GestureDetector(
      onTap: () => _showAmanahActions(context, record),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: glassSurfaceDecoration(context, radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(isDebt ? Icons.south_west_rounded : Icons.north_east_rounded, size: 18, color: accent),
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
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_counterpartyLabel(record.type)}${record.counterparty}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _fmtAmount(remaining, record.currency),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (partly)
                      Text(
                        'of ${_fmtAmount(record.amount, record.currency)}',
                        style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                      ),
                    // A debt is owed in the currency it was incurred in —
                    // switching reporting currency doesn't change that you owe
                    // ₹100. The row stays native; the converted equivalent goes
                    // underneath so it doesn't look broken beside a converted
                    // total.
                    if (record.currency != record.reportingCurrency)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          record.reportingAmount == null
                              ? 'rate unavailable'
                              : '≈ ${_fmtAmount(_reportingRemaining(record), record.reportingCurrency)}',
                          style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (partly || due != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (due != null) _DueChip(info: due),
                  if (due != null) const SizedBox(width: 8),
                  if (partly)
                    Expanded(
                      child: _AmanaProgressTrack(value: record.progress, color: accent, showPercent: true),
                    )
                  else
                    const Spacer(),
                ],
              ),
            ],
            if (notes != null && notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '“$notes”',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: context.nc.textMuted),
              ),
            ],
            if (isDebt && !record.isPaid) ...[
              const SizedBox(height: 12),
              record.goalId != null ? _DebtGoalChip(record: record) : _CreateDebtGoal(record: record),
            ],
          ],
        ),
      ),
    );
  }
}

/// A debt that has a pay-down goal says so, and opens it. Its monthly plan is that goal's.
class _DebtGoalChip extends ConsumerWidget {
  final AmanahRecord record;
  const _DebtGoalChip({required this.record});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(goalsProvider.select((s) => s.goals.where((g) => g.id == record.goalId).firstOrNull));
    final teal = GoalTone.teal.color(context);
    final plan = goal?.plan;
    return Semantics(
      button: true,
      label: 'Open the pay-down goal',
      child: GestureDetector(
        key: const Key('debt-goal-chip'),
        onTap: () => context.push('/goals/${record.goalId}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
          decoration: BoxDecoration(color: teal.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              GoalIconBadge(icon: GoalIcon.debtFree, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  goal == null
                      ? 'Pay-down goal'
                      : plan != null && plan.monthlyTarget > 0
                      ? 'Goal · ${goal.name} · ${_fmtAmount(plan.monthlyTarget, goal.currency)} a month'
                      : 'Goal · ${goal.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: teal),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: teal),
            ],
          ),
        ),
      ),
    );
  }
}

/// A debt with no goal: why a date helps, and one tap to make the goal.
class _CreateDebtGoal extends StatelessWidget {
  final AmanahRecord record;
  const _CreateDebtGoal({required this.record});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (record.dueDate == null)
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: nc.goldLight, borderRadius: BorderRadius.circular(12)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, size: 16, color: NafiaColors.gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No date, so the whole balance is set aside from every month until it\u2019s paid. A date spreads it out.',
                    style: TextStyle(fontSize: 11.5, height: 1.4, color: nc.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton.icon(
            key: const Key('debt-create-goal'),
            onPressed: () => context.push('/goals/new?amanahId=${record.id}'),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Create a pay-down goal'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(64, 44),
              foregroundColor: nc.brandAccent,
              side: BorderSide(color: nc.brandAccent, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

double _reportingRemaining(AmanahRecord r) =>
    ((r.reportingAmount ?? 0) - (r.reportingPaidAmount ?? 0)).clamp(0.0, double.maxFinite);

// ─────────────────────────────────────────────────────────────────────────────
// Due-date chip
// ─────────────────────────────────────────────────────────────────────────────

enum _DueTone { overdue, soon, normal }

class _DueInfo {
  final String label;
  final _DueTone tone;
  const _DueInfo(this.label, this.tone);
}

_DueInfo? _dueStatus(String? iso) {
  if (iso == null) return null;
  final d = DateTime.tryParse(iso);
  if (d == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final due = DateTime(d.year, d.month, d.day);
  final days = due.difference(today).inDays;
  final short = friendlyIsoDate(iso, pattern: 'MMM d');
  if (days < 0) return _DueInfo('Overdue · $short', _DueTone.overdue);
  if (days == 0) return const _DueInfo('Due today', _DueTone.soon);
  if (days <= 7) return _DueInfo('Due in ${days}d', _DueTone.soon);
  return _DueInfo('Due $short', _DueTone.normal);
}

class _DueChip extends StatelessWidget {
  final _DueInfo info;
  const _DueChip({required this.info});

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (info.tone) {
      _DueTone.overdue => (context.nc.negativeSurface, context.nc.negative),
      _DueTone.soon => (context.nc.warningSurface, context.nc.warning),
      _DueTone.normal => (context.nc.muted, context.nc.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            info.label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }
}
