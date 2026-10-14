part of '../transaction_kind_sheet.dart';

// ── Pieces ────────────────────────────────────────────────────────────────────

/// A step's title (and the way back, past the first), in the shape the app's
/// other scrollable sheets use.
class _Header extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onBack;

  const _Header({required this.title, required this.subtitle, this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(onBack == null ? 24 : 12, 8, 24, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (onBack != null)
            IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: context.nc.textPrimary,
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: context.nc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One rounded surface holding a run of rows with hairlines between them — the
/// grouped-list shape the app's settings use — instead of a stack of separately
/// bordered boxes with a gap each.
class _Group extends StatelessWidget {
  final List<Widget> children;

  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.nc.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 52,
                color: context.nc.border,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One of the four types. Tapping it is the answer (or opens the step for what
/// it is paired with, when [opensStep]); the current one is marked with a check.
class _TypeRow extends StatelessWidget {
  final TransactionKind kind;
  final bool selected;
  final bool opensStep;
  final String explanation;
  final VoidCallback onTap;

  const _TypeRow({
    required this.kind,
    required this.selected,
    required this.opensStep,
    required this.explanation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = kindPresentation(kind);
    final accent = selected ? NafiaColors.brand : context.nc.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(p.icon, size: 20, color: accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        explanation,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (selected)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 20,
                    color: NafiaColors.brand,
                  ),
                if (opensStep)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: context.nc.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Refunded $25.00 of $40.00", with a bar — how much of what was spent has
/// come back so far, updating as credits are ticked. It fills brand-coloured
/// and, when everything has come back, green.
class _RefundTally extends StatelessWidget {
  final double refunded;
  final double total;
  final String? currency;

  const _RefundTally({
    required this.refunded,
    required this.total,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = total <= 0 ? 0.0 : (refunded / total).clamp(0.0, 1.0);
    final full = total > 0 && refunded >= total - 0.005;
    return Semantics(
      label:
          'Refunded ${formatAmount(refunded, currency)} of ${formatAmount(total, currency)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Refunded',
                style: TextStyle(fontSize: 13, color: context.nc.textMuted),
              ),
              const Spacer(),
              Text(
                '${formatAmount(refunded, currency)} of ${formatAmount(total, currency)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: full ? context.nc.positive : context.nc.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration: kListItemMotion,
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: context.nc.border,
                color: full ? context.nc.positive : NafiaColors.brand,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  final VoidCallback onRetry;

  const _LoadError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Couldn’t load suggestions.',
              style: TextStyle(fontSize: 13, color: context.nc.textMuted),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// One candidate: a row that could be paired with, or a credit that could have
/// refunded this. Single-choice steps mark only the current one with a check
/// (tapping is the answer); the multi-choice step shows checkboxes.
class _CandidateRow extends StatelessWidget {
  final Transaction transaction;
  final String? account;

  /// A second, quieter line — "$15.00 already refunded", "More than what's left".
  final String? note;
  final bool selected;
  final bool multi;
  final bool enabled;
  final VoidCallback onTap;

  const _CandidateRow({
    required this.transaction,
    required this.account,
    required this.selected,
    required this.onTap,
    this.note,
    this.multi = false,
    this.enabled = true,
  });

  static final DateFormat _date = DateFormat('MMM d');

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final subtitle = [_date.format(t.date), ?account].join(' · ');
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  // The selection lives on the left, ticked or not, and stays there
                  // when chosen: a checkbox for several, a radio for one.
                  _Indicator(selected: selected, multi: multi),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.merchantName ?? t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textMuted,
                          ),
                        ),
                        if (note != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: enabled
                                  ? context.nc.positive
                                  : context.nc.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatSignedAmount(-t.amount, t.isoCurrencyCode),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: t.amount < 0
                          ? context.nc.positive
                          : context.nc.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The way out of a single-choice step when nothing on file fits.
class _NoneRow extends StatelessWidget {
  final String label;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  const _NoneRow({
    required this.label,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                _Indicator(selected: selected, multi: false),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hint,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The selection mark at the left of a choice row: a radio when one thing can be
/// chosen, a checkbox when several can. Always drawn — empty when unselected — so
/// the column never has a gap where the mark will go, and filled in place when
/// chosen rather than moving anywhere.
class _Indicator extends StatelessWidget {
  final bool selected;
  final bool multi;

  const _Indicator({required this.selected, required this.multi});

  @override
  Widget build(BuildContext context) {
    final icon = multi
        ? (selected
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded)
        : (selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_unchecked_rounded);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: Icon(
        icon,
        key: ValueKey(icon),
        size: 20,
        color: selected ? NafiaColors.brand : context.nc.textMuted,
      ),
    );
  }
}

/// A candidate row's shape, while the server ranks them.
class _CandidateSkeleton extends StatelessWidget {
  const _CandidateSkeleton();

  @override
  Widget build(BuildContext context) {
    const title = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    const sub = TextStyle(fontSize: 12);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 36),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonText(sample: 'Merchant name', style: title),
                  SizedBox(height: 2),
                  SkeletonText(sample: 'Sep 00 · Account', style: sub),
                ],
              ),
            ),
            SkeletonText(sample: r'$000.00', style: title),
          ],
        ),
      ),
    );
  }
}
