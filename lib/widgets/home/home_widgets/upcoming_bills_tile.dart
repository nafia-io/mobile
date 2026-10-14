part of '../home_widgets.dart';

// ── Upcoming Bills tile ──────────────────────────────────────────────────────

class _BillsBentoTile extends ConsumerWidget {
  const _BillsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(upcomingBillsProvider);
    final showSkeleton = state.isLoading && state.bills.isEmpty;

    // No longer wrapped in Expanded+Center — that relied on the old
    // side-by-side Row+IntrinsicHeight layout stretching this tile to
    // Budgets' height. Now every tile is a standalone full-width entry in a
    // vertical list (see HomeOverviewBento), so this gets loose (unbounded)
    // height like the Budgets tile's own empty/error states already do.
    final Widget child;
    if (showSkeleton) {
      child = const _BillsBentoSkeleton();
    } else if (state.isSyncing && state.bills.isEmpty) {
      child = const _SnapshotEmptyState(
        icon: Icons.sync_rounded,
        label: 'Syncing your bank data…',
      );
    } else if (state.error != null && state.bills.isEmpty) {
      child = const _SnapshotEmptyState(
        icon: Icons.error_outline_rounded,
        label: 'Could not load bills.',
      );
    } else if (state.bills.isEmpty) {
      child = const _SnapshotEmptyState(
        feature: FeatureIcon.bills,
        label: 'No bills due in the next 7 days.',
      );
    } else {
      child = _BillsBentoContent(
        bills: state.bills,
        count: state.dueCount,
        windowDays: state.windowDays,
        total: state.total,
        currency: state.currency,
        incomplete: state.totalIncomplete,
      );
    }

    return _BentoTile(
      onTap: () => context.push('/recurring'),
      feature: FeatureIcon.bills,
      iconColor: NafiaColors.gold,
      label: 'Upcoming bills',
      child: child,
    );
  }
}

/// How many bill rows the tile lists before "+N more".
const int _kBillRows = 3;

/// The look-ahead window assumed only when the server doesn't say (an older
/// build, before it echoed `windowDays`).
const int _kFallbackBillWindowDays = 7;

/// The strip draws one cell per day; a window wider than this reads as a smear,
/// so the tile just omits it.
const int _kMaxStripDays = 14;

class _BillsBentoContent extends StatelessWidget {
  final List<UpcomingBill> bills;

  /// Every bill due in the window — [bills] is the server-capped rows.
  final int count;

  /// The window the server counted, in days; null from an older server.
  final int? windowDays;

  /// Server-converted total in [currency] (the reporting currency). Null on an
  /// older server — we then fall back to summing the native rows, exactly the
  /// pre-conversion behaviour.
  final double? total;
  final String? currency;

  /// A bill's currency couldn't be converted — show "—" for the total, matching
  /// budgets / goals / recurring subscriptions.
  final bool incomplete;

  const _BillsBentoContent({
    required this.bills,
    required this.count,
    this.windowDays,
    this.total,
    this.currency,
    this.incomplete = false,
  });

  @override
  Widget build(BuildContext context) {
    final currFmt = currencyFormatFor(currency, decimalDigits: 0);
    final totalLabel = incomplete
        ? '${currencySymbolFor(currency)}—'
        : currFmt.format(
            total ?? bills.fold<double>(0.0, (s, b) => s + b.amount),
          );
    final sorted = bills.toList()
      ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
    final shown = sorted.take(_kBillRows).toList();
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final window = windowDays ?? _kFallbackBillWindowDays;
    // Today plus the window: a 7-day window is eight cells.
    final stripDays = window + 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(totalLabel, style: _tileFigureStyle(context)),
        const SizedBox(height: 2),
        Text(
          '$count ${count == 1 ? "bill" : "bills"} · '
          '${window == 1 ? "next day" : "next $window days"}',
          style: _tileCaptionStyle(context),
        ),
        const SizedBox(height: 14),
        if (stripDays <= _kMaxStripDays) ...[
          _BillsWeekStrip(today: day, bills: bills, days: stripDays),
          const SizedBox(height: 8),
        ],
        Divider(height: 1, thickness: 1, color: context.nc.border),
        const SizedBox(height: 14),
        for (int i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _BillRow(
            bill: shown[i],
            daysUntil: calendarDaysBetween(day, shown[i].nextDueDate),
            currency: currency,
          ),
        ],
        if (count > shown.length) ...[
          const SizedBox(height: 12),
          Text(
            '+${count - shown.length} more',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: context.nc.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

/// Today and the next seven days, one cell each, with the days a bill lands on
/// marked — so "next 7 days" is something you can see, not just read.
class _BillsWeekStrip extends StatelessWidget {
  /// Cells to draw — today plus the server's window.
  final int days;

  final DateTime today;
  final List<UpcomingBill> bills;

  const _BillsWeekStrip({
    required this.today,
    required this.bills,
    required this.days,
  });

  @override
  Widget build(BuildContext context) {
    final due = {
      for (final b in bills) calendarDaysBetween(today, b.nextDueDate),
    };
    return Row(
      children: [
        for (int i = 0; i < days; i++)
          Expanded(
            child: _WeekDayCell(
              // DateTime(y, m, d + i) rolls over month ends and DST correctly.
              date: DateTime(today.year, today.month, today.day + i),
              isToday: i == 0,
              hasBill: due.contains(i),
            ),
          ),
      ],
    );
  }
}

class _WeekDayCell extends StatelessWidget {
  final DateTime date;
  final bool isToday;
  final bool hasBill;

  const _WeekDayCell({
    required this.date,
    required this.isToday,
    required this.hasBill,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final letter = DateFormat('E').format(date).substring(0, 1);
    return LayoutBuilder(
      builder: (context, c) {
        final d = c.maxWidth < 32 ? c.maxWidth : 32.0;
        return Semantics(
          // Its own node: without `container`, the eight cells merge into one
          // run-on label for a screen reader.
          container: true,
          label:
              '${DateFormat('EEEE d MMMM').format(date)}'
              '${isToday ? ', today' : ''}${hasBill ? ', bill due' : ''}',
          excludeSemantics: true,
          child: Column(
            children: [
              Text(
                letter,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isToday ? NafiaColors.brand : nc.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: d,
                height: d,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isToday
                      ? NafiaColors.brand
                      : hasBill
                      ? NafiaColors.gold.withValues(alpha: 0.10)
                      : null,
                  border: hasBill && !isToday
                      ? Border.all(
                          color: NafiaColors.gold.withValues(alpha: 0.22),
                        )
                      : null,
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isToday || hasBill
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: isToday
                        ? Colors.white
                        : hasBill
                        ? NafiaColors.gold
                        : nc.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasBill ? NafiaColors.gold : Colors.transparent,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BillRow extends StatelessWidget {
  final UpcomingBill bill;
  final int daysUntil;

  /// The reporting currency, for a bill stream cached before its own currency
  /// was captured.
  final String? currency;

  const _BillRow({required this.bill, required this.daysUntil, this.currency});

  @override
  Widget build(BuildContext context) {
    final urgent = daysUntil <= 3;
    final when = daysUntil <= 0
        ? 'today'
        : daysUntil == 1
        ? 'tomorrow'
        : 'in $daysUntil days';
    // Per-row amounts stay in the bill's own currency (native rows, converted
    // totals — the rule everywhere else in the app).
    final amount = currencyFormatFor(
      bill.isoCurrencyCode ?? currency,
      decimalDigits: 2,
    ).format(bill.amount);

    return Row(
      children: [
        MerchantLogo(
          name: bill.displayName,
          logoUrl: bill.logoUrl,
          size: 38,
          radius: 11,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bill.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${DateFormat('EEE, MMM d').format(bill.nextDueDate)} · $when',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: urgent ? context.nc.warning : context.nc.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          amount,
          style: GoogleFonts.dmMono(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: context.nc.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _BillsBentoSkeleton extends StatefulWidget {
  const _BillsBentoSkeleton();

  @override
  State<_BillsBentoSkeleton> createState() => _BillsBentoSkeletonState();
}

class _BillsBentoSkeletonState extends State<_BillsBentoSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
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
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80,
                height: 18,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 96,
                height: 10,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              for (int i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 30,
                      height: 14,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared empty state ──────────────────────────────────────────────────────

class _SnapshotEmptyState extends StatelessWidget {
  /// A Material glyph for a transient state (syncing, failed); a feature's own
  /// icon for "nothing here yet" — one of the two, never both.
  final IconData? icon;
  final FeatureIcon? feature;
  final String label;

  const _SnapshotEmptyState({this.icon, this.feature, required this.label})
    : assert(
        (icon == null) != (feature == null),
        'Give an icon or a feature, not both',
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (feature != null)
            FeatureGlyph(feature: feature!, color: context.nc.textMuted)
          else
            Icon(icon, size: 20, color: context.nc.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: context.nc.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
