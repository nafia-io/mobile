import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../models/recurring_stream.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/recurring_provider.dart';
import '../../services/api_service.dart' show RecurringReady, RecurringSyncing;
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../brand_hero_card.dart';
import '../recurring/recurring_rows.dart';
import 'connect_account_placeholder.dart';

import '../glass_card.dart';

/// How far ahead the Upcoming tab (and Home's Upcoming Bills tile) looks.
const _upcomingDays = 7;

/// Which of the Recurring screen's two tabs this body renders.
enum RecurringView { upcoming, all }

/// One tab of the Recurring screen. The tab switching itself lives in the
/// screen's [PageTabHeader] / `SwipeableTabView`, like Wallet and Insights —
/// each tab is just a scrolling list.
class RecurringTab extends ConsumerStatefulWidget {
  final AccountsState accountsState;
  final RecurringView view;

  const RecurringTab({
    super.key,
    required this.accountsState,
    this.view = RecurringView.upcoming,
  });

  @override
  ConsumerState<RecurringTab> createState() => _RecurringTabState();
}

class _RecurringTabState extends ConsumerState<RecurringTab>
    with AutomaticKeepAliveClientMixin {
  // Keeps the page (and its scroll position) when swiped away and back.
  @override
  bool get wantKeepAlive => true;

  void _open(RecurringStream s) =>
      context.push('/recurring/${Uri.encodeComponent(s.streamId)}');

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (accountsConfirmedEmpty(widget.accountsState)) {
      return const ConnectAccountPlaceholder(
        message:
            'Link a bank account in Wallet to see your recurring '
            'subscriptions here.',
      );
    }

    final streamsAsync = ref.watch(recurringStreamsProvider);
    final categoryNames = ref.watch(categoryNamesProvider);
    final primaryCurrency = ref.watch(primaryCurrencyProvider);

    return streamsAsync.when(
      loading: () => const _RecurringSkeleton(),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: FetchErrorState(
            title: 'Could not load recurring data.',
            onRetry: () => ref.invalidate(recurringStreamsProvider),
          ),
        ),
      ),
      data: (fetch) {
        if (fetch is RecurringSyncing<RecurringStreamsDto>) {
          return _SyncingSubscriptions(
            onRetry: () => ref.invalidate(recurringStreamsProvider),
          );
        }
        final dto = (fetch as RecurringReady<RecurringStreamsDto>).data;
        final live = dto.outflowStreams.where((s) => s.isLive).toList();
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final currency = dto.currency ?? primaryCurrency;

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            20,
            16,
            context.navBarClearance + 20,
          ),
          children: widget.view == RecurringView.upcoming
              ? _upcomingChildren(live, today, currency, categoryNames)
              : _allChildren(live, today, currency, categoryNames),
        );
      },
    );
  }

  String _titleOf(RecurringStream s, Map<String, String> categoryNames) =>
      s.displayName(s.category == null ? null : categoryNames[s.category]);

  // ── Upcoming ───────────────────────────────────────────────────────────

  List<Widget> _upcomingChildren(
    List<RecurringStream> live,
    DateTime today,
    String currency,
    Map<String, String> categoryNames,
  ) {
    final due = live.where((s) => s.isDueWithin(today, _upcomingDays)).toList()
      ..sort((a, b) {
        final byDate = a.nextExpectedDate.compareTo(b.nextExpectedDate);
        return byDate != 0 ? byDate : b.lastAmount.compareTo(a.lastAmount);
      });
    final dueIds = {for (final s in due) s.streamId};
    // A weekly charge can be both "paid yesterday" and "due in 6 days" — it
    // belongs with what's still to come, not listed twice.
    final paid =
        live
            .where(
              (s) =>
                  !dueIds.contains(s.streamId) &&
                  s.paidWithin(today, _upcomingDays),
            )
            .toList()
          ..sort((a, b) => b.lastDate.compareTo(a.lastDate));

    final fmt = currencyFormatFor(currency, decimalDigits: 2);
    final dash = '${currencySymbolFor(currency)}—';
    String money(Iterable<RecurringStream> g) {
      final sum = RecurringSum.charges(g, currency);
      return sum.incomplete ? dash : fmt.format(sum.amount);
    }

    return [
      _Hero(
        label: 'Due in the next $_upcomingDays days',
        figure: money(due),
        stats: [
          HeroStat(
            label: 'Charges',
            value: '${due.length}',
            color: const Color(0xFFFCD34D),
          ),
          HeroStat(
            label: 'Subscriptions',
            value: money(due.where((s) => !s.isBill)),
            color: const Color(0xFF6EE7B7),
          ),
          HeroStat(
            label: 'Bills',
            value: money(due.where((s) => s.isBill)),
            color: const Color(0xFFFCA5A5),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (due.isEmpty && paid.isEmpty)
        const _EmptyUpcoming()
      else ...[
        for (final s in due)
          _gap(
            RecurringRow(
              stream: s,
              title: _titleOf(s, categoryNames),
              subtitle:
                  '${s.frequencyLabel} · ${dueLabel(s.daysUntilNext(today))}',
              chip: (label: 'Due', tone: ChipTone.due),
              onTap: () => _open(s),
            ),
          ),
        if (paid.isNotEmpty) ...[
          const SizedBox(height: 12),
          const _SectionLabel('Already paid this week'),
          const SizedBox(height: 10),
          for (final s in paid)
            _gap(
              RecurringRow(
                stream: s,
                title: _titleOf(s, categoryNames),
                subtitle:
                    '${s.frequencyLabel} · Paid ${DateFormat('MMM d').format(s.lastDate)}',
                chip: (label: 'Paid', tone: ChipTone.paid),
                dimmed: true,
                onTap: () => _open(s),
              ),
            ),
        ],
      ],
    ];
  }

  // ── All ────────────────────────────────────────────────────────────────

  List<Widget> _allChildren(
    List<RecurringStream> live,
    DateTime today,
    String currency,
    Map<String, String> categoryNames,
  ) {
    final fmt = currencyFormatFor(currency, decimalDigits: 2);
    final fmt0 = currencyFormatFor(currency, decimalDigits: 0);
    final dash = '${currencySymbolFor(currency)}—';
    String monthlyOf(Iterable<RecurringStream> g, {NumberFormat? f}) {
      final sum = RecurringSum.monthly(g, currency);
      return sum.incomplete ? dash : (f ?? fmt).format(sum.amount);
    }

    Widget row(RecurringStream s) => _gap(
      RecurringRow(
        stream: s,
        title: _titleOf(s, categoryNames),
        subtitle: nextLine(s),
        chip: statusChipFor(s, today),
        onTap: () => _open(s),
      ),
    );

    final all = RecurringSum.monthly(live, currency);
    final header = _Hero(
      label: 'All recurring charges',
      figure: monthlyOf(live),
      figureSuffix: '/mo',
      stats: [
        HeroStat(
          label: 'Per year',
          value: all.incomplete ? dash : fmt0.format(all.amount * 12),
          color: const Color(0xFFFCD34D),
        ),
        HeroStat(
          label: 'Subscriptions',
          value: monthlyOf(live.where((s) => !s.isBill)),
          color: const Color(0xFF6EE7B7),
        ),
        HeroStat(
          label: 'Bills',
          value: monthlyOf(live.where((s) => s.isBill)),
          color: const Color(0xFFFCA5A5),
        ),
      ],
    );

    if (live.isEmpty) {
      return [header, const SizedBox(height: 16), _EmptySubscriptions()];
    }

    double monthlyCost(RecurringStream s) =>
        s.monthlyIn(currency) ?? s.monthlyAmount;

    final subs = live.where((s) => !s.isBill).toList()
      ..sort((a, b) => monthlyCost(b).compareTo(monthlyCost(a)));
    final bills = live.where((s) => s.isBill).toList()
      ..sort((a, b) => monthlyCost(b).compareTo(monthlyCost(a)));

    return [
      header,
      const SizedBox(height: 16),
      if (subs.isNotEmpty) ...[
        _GroupHeader(
          label:
              '${subs.length} ${subs.length == 1 ? 'subscription' : 'subscriptions'}',
          trailing: '${monthlyOf(subs)}/mo',
        ),
        const SizedBox(height: 10),
        for (final s in subs) row(s),
      ],
      if (subs.isNotEmpty && bills.isNotEmpty) const SizedBox(height: 12),
      if (bills.isNotEmpty) ...[
        _GroupHeader(
          label:
              '${bills.length} ${bills.length == 1 ? 'bill' : 'bills'} & utilities',
          trailing: '${monthlyOf(bills)}/mo',
        ),
        const SizedBox(height: 10),
        for (final s in bills) row(s),
      ],
    ];
  }

  static Widget _gap(Widget row) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: row);
}

// ── Skeleton ──────────────────────────────────────────────────────────────────

class _RecurringSkeleton extends StatefulWidget {
  const _RecurringSkeleton();

  @override
  State<_RecurringSkeleton> createState() => _RecurringSkeletonState();
}

class _RecurringSkeletonState extends State<_RecurringSkeleton>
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
      begin: 0.3,
      end: 0.7,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double radius = 8}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: context.nc.borderLight,
      borderRadius: BorderRadius.circular(radius),
    ),
  );

  Widget _heroBox(double w, double h, {double radius = 6}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.25),
      borderRadius: BorderRadius.circular(radius),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16,
              20,
              16,
              context.navBarClearance + 20,
            ),
            children: [
              BrandHeroCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _heroBox(130, 11),
                    const SizedBox(height: 10),
                    _heroBox(150, 30, radius: 8),
                    const SizedBox(height: 16),
                    const HeroDivider(),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _heroBox(56, 28),
                        _heroBox(56, 28),
                        _heroBox(56, 28),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _box(120, 11),
              const SizedBox(height: 12),
              for (int i = 0; i < 5; i++) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  decoration: glassSurfaceDecoration(context, radius: 16),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _box(i.isEven ? 100.0 : 80.0, 13),
                            const SizedBox(height: 6),
                            _box(60, 10),
                          ],
                        ),
                      ),
                      _box(50, 13),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Hero ──────────────────────────────────────────────────────────────────────

/// The brand-gradient summary card (see [BrandHeroCard]): a label, the
/// headline figure, and a row of three terms beneath it.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.label,
    required this.figure,
    this.figureSuffix,
    required this.stats,
  });

  final String label;
  final String figure;
  final String? figureSuffix;
  final List<HeroStat> stats;

  @override
  Widget build(BuildContext context) {
    return BrandHeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HeroLabel(label),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: figure,
                style: heroFigureStyle,
                children: [
                  if (figureSuffix != null)
                    TextSpan(
                      text: figureSuffix,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                ],
              ),
              maxLines: 1,
            ),
          ),
          const SizedBox(height: 16),
          const HeroDivider(),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const HeroStatDivider(),
                Expanded(child: stats[i]),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: context.nc.textSecondary,
        letterSpacing: 0.8,
      ),
    );
  }
}

/// "5 SUBSCRIPTIONS ........ $46.46/mo"
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, this.trailing});

  final String label;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _SectionLabel(label)),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(fontSize: 12, color: context.nc.textSecondary),
          ),
      ],
    );
  }
}

class _EmptyUpcoming extends StatelessWidget {
  const _EmptyUpcoming();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(
            Icons.event_available_rounded,
            size: 44,
            color: context.nc.textMuted,
          ),
          const SizedBox(height: 12),
          Text(
            'Nothing due in the next $_upcomingDays days',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Switch to All to see every recurring charge.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }
}

class _SyncingSubscriptions extends StatefulWidget {
  const _SyncingSubscriptions({required this.onRetry});

  final VoidCallback onRetry;

  @override
  State<_SyncingSubscriptions> createState() => _SyncingSubscriptionsState();
}

class _SyncingSubscriptionsState extends State<_SyncingSubscriptions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: RotationTransition(
                turns: _ctrl,
                child: Icon(
                  Icons.sync_rounded,
                  size: 48,
                  color: context.nc.brandAccent,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Syncing your bank data',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'This can take a moment for newly linked\naccounts. Check back shortly.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textMuted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: widget.onRetry,
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  'Try again',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.nc.brandAccent,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySubscriptions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.repeat_rounded, size: 48, color: context.nc.textMuted),
            SizedBox(height: 14),
            Text(
              'No recurring subscriptions detected',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Connect more accounts or wait for\ntransaction history to accumulate.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textMuted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
