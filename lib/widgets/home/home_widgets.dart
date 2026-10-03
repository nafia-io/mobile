import 'dart:math' as math;

import '../../utils/currency_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../utils/calendar_date.dart';
import '../../config/theme.dart';
import '../../providers/subscription_provider.dart';
import '../../models/budget.dart';
import '../../models/goal.dart';
import '../../providers/auth_provider.dart';
import '../../providers/budgets_provider.dart';
import '../../providers/amanah_summary_provider.dart';
import '../../providers/goals_provider.dart';
import '../../providers/home_summary_provider.dart';
import '../../providers/upcoming_bills_provider.dart';
import '../recurring/merchant_logo.dart';
import '../../utils/budget_status.dart';
import '../../utils/month_pace.dart';
import '../../services/api_service.dart';
import '../../services/home_hero_page_pref.dart';
import '../../services/home_bento_order_pref.dart';
import '../../widgets/islamic_header_background.dart';
import '../budgets/budget_progress_bar.dart';
import '../progress_ring.dart';
import '../skeleton_text.dart';
import '../nafia_mark.dart';
import '../feature_icon.dart';
import '../glass_card.dart';
import '../pressable_scale.dart';

// Header value skeletons use the shared SkeletonText (white pulse). See
// widgets/skeleton_text.dart.
// ─────────────────────────────────────────────────────────────────────────────
// Collapsing header — logo + notification/settings buttons always stay put;
// the net worth total and income/spent/sadaqah chips shrink and fade out as
// [t] goes from 0 (expanded) to 1 (collapsed). Driven by
// [SnapCollapsingHeader] (widgets/navigation/snap_collapsing_header.dart,
// wired in from home_screen.dart) — `t` is that widget's own
// AnimationController value, always animating toward exactly 0 or 1, never
// tracking raw scroll position: NestedScrollView's own pinned/floating
// sliver headers still track the finger continuously mid-drag (proven not
// to reliably rest at only the two ends inside a NestedScrollView), and a
// bare scroll listener can only *observe* scroll, not stop the body from
// moving while the header is still mid-snap — SnapCollapsingHeader actually
// locks the body's scroll physics for the transition instead.
// ─────────────────────────────────────────────────────────────────────────────

class HomeCollapsingHeader extends StatelessWidget {
  static const double topBarHeight = 64;
  // The hero renders a single net-worth figure + the "Across N accounts" line —
  // no on-screen currency disclosure (a failed conversion is surfaced as a
  // transient toast from HomeScreen instead), so this stays a fixed value.
  static const double heroHeight = 236;

  /// Total header height at `t == 0` / `t == 1`, including the status-bar
  /// inset the internal [SafeArea] consumes — mirrors
  /// `PageTabHeader.expandedHeight`/`.collapsedHeight`, which
  /// `SnapCollapsingHeader` needs to size and translate the scrolling
  /// content beneath it.
  static double expandedHeight(BuildContext context) =>
      topBarHeight + heroHeight + MediaQuery.paddingOf(context).top;

  static double collapsedHeight(BuildContext context) =>
      topBarHeight + MediaQuery.paddingOf(context).top;

  final double netWorth;

  /// Currency all figures are in (the user's primary currency).
  final String currency;

  /// Raw per-currency account totals — non-empty & >1 key means a multi-currency disclosure line.
  final Map<String, double> netWorthByCurrency;

  /// Currencies excluded from [netWorth] because no rate was available.
  final Map<String, double> netWorthUnconvertible;
  final int accountCount;

  /// True once any summary response has landed — until then the net-worth
  /// headline is a skeleton rather than "$0.00".
  final bool netWorthKnown;

  /// The three swipeable slides. Null until that slide has been fetched (lazily,
  /// one per swipe) — a null bucket renders as skeletons.
  final HomePeriodTotals? month;
  final HomePeriodTotals? year;
  final HomePeriodTotals? allTime;

  /// Debt (owed + change vs. that slide's own period start) — see
  /// `HomeSummary.debtFor` for why this rides alongside [month]/[year]/[allTime]
  /// rather than as one shared value.
  final DebtSummary? debtMonth;
  final DebtSummary? debtYear;
  final DebtSummary? debtAllTime;

  /// e.g. "September 2026" and "2026" — the current period in the device's zone.
  final String monthLabel;
  final String yearLabel;

  /// Fired with the slide the user just swiped to, so its figures can be fetched.
  final ValueChanged<HomePeriod> onPeriodShown;
  final double t;

  /// Unread notifications, for the badge on the bell. 0 hides it.
  final int unreadCount;
  final VoidCallback onNotificationTap;
  final VoidCallback onProfileTap;
  final VoidCallback onQuickSettingsTap;

  /// Whether the Sadaqah/Debt stat chips show on the hero — see
  /// `HomeDisplayPrefsProvider`/`widgets/home/quick_settings_sheet.dart`.
  /// Income and Spent are never optional.
  final bool showSadaqah;
  final bool showDebt;

  /// Opens the net-worth breakdown sheet — fired only from the "Total Net
  /// Worth" slide's headline, the other two slides (month/year) aren't
  /// tappable.
  final VoidCallback? onNetWorthTap;

  const HomeCollapsingHeader({
    super.key,
    required this.netWorth,
    this.currency = 'USD',
    this.netWorthByCurrency = const {},
    this.netWorthUnconvertible = const {},
    required this.accountCount,
    required this.netWorthKnown,
    required this.month,
    required this.year,
    required this.allTime,
    this.debtMonth,
    this.debtYear,
    this.debtAllTime,
    required this.monthLabel,
    required this.yearLabel,
    required this.onPeriodShown,
    required this.t,
    this.unreadCount = 0,
    required this.onNotificationTap,
    required this.onProfileTap,
    required this.onQuickSettingsTap,
    this.showSadaqah = true,
    this.showDebt = true,
    this.onNetWorthTap,
  });

  /// The net worth figure to headline, in the reporting currency the server
  /// converted it to. If any held currency couldn't be converted the total is
  /// understated (or, when nothing converted, a meaningless 0), so we show "—"
  /// rather than a wrong or partial figure — consistent with the income / spent
  /// / sadaqah chips. HomeScreen raises a toast naming which currencies and why.
  String _netWorthDisplay(NumberFormat baseFmt) =>
      netWorthUnconvertible.isNotEmpty ? '—' : baseFmt.format(netWorth);

  @override
  Widget build(BuildContext context) {
    final currencyFmt = currencyFormatFor(currency, decimalDigits: 2);
    final heroFraction = (1 - t).clamp(0.0, 1.0);
    final netWorthHeadline = netWorthKnown
        ? _netWorthDisplay(currencyFmt)
        : null;

    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: topBarHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(
                  children: [
                    const _NafiaLogo(),
                    const Spacer(),
                    _HeaderIconButton(
                      icon: Icons.tune_rounded,
                      onTap: onQuickSettingsTap,
                    ),
                    const SizedBox(width: 10),
                    _HeaderIconButton(
                      icon: Icons.notifications_none_rounded,
                      onTap: onNotificationTap,
                      badgeCount: unreadCount,
                    ),
                    const SizedBox(width: 10),
                    _HeaderIconButton(
                      icon: Icons.person_outline_rounded,
                      onTap: onProfileTap,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: heroHeight * heroFraction,
              child: ClipRect(
                child: OverflowBox(
                  minHeight: heroHeight,
                  maxHeight: heroHeight,
                  alignment: Alignment.topCenter,
                  child: Opacity(
                    opacity: heroFraction,
                    child: _HeroPager(
                      currency: currency,
                      netWorthHeadline: netWorthHeadline,
                      accountCount: accountCount,
                      month: month,
                      year: year,
                      allTime: allTime,
                      debtMonth: debtMonth,
                      debtYear: debtYear,
                      debtAllTime: debtAllTime,
                      monthLabel: monthLabel,
                      yearLabel: yearLabel,
                      onPeriodShown: onPeriodShown,
                      showSadaqah: showSadaqah,
                      showDebt: showDebt,
                      onNetWorthTap: onNetWorthTap,
                    ),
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

// ─────────────────────────────────────────────────────────────────────────────
// Nafia Logo (crescent + italic "nafia" in Fraunces)
// ─────────────────────────────────────────────────────────────────────────────

class _NafiaLogo extends StatelessWidget {
  const _NafiaLogo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const NafiaMark(height: 22),
        const SizedBox(width: 8),
        Text(
          'nafia',
          style: GoogleFonts.fraunces(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            fontStyle: FontStyle.italic,
            color: Colors.white,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  /// Drawn as a badge over the icon when > 0, capped at "9+".
  ///
  /// Capped for *display* only — the count itself stays exact upstream, so nothing
  /// downstream has to work out what a badge reading "9+" actually meant.
  final int badgeCount;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    // A compact icon button reads its own press feedback most clearly with a
    // more pronounced sink than a full card gets — see pressable_scale.dart.
    return PressableScale(
      onTap: onTap,
      scale: 0.86,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          // The badge overhangs the circle, so it must not be clipped to it.
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            if (badgeCount > 0)
              Positioned(
                top: -2,
                right: -2,
                child: _HeaderBadge(count: badgeCount),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  const _HeaderBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count > 9 ? '9+' : '$count';
    return Container(
      // A pill rather than a fixed circle: "9+" is wider than "3", and a circle
      // sized for the wider case looks wrong around a single digit.
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: NafiaColors.gold,
        borderRadius: BorderRadius.circular(9),
        // The header is a brand gradient and the badge is gold; a ring in the
        // header's own ink is what keeps the two from bleeding into each other.
        border: Border.all(color: NafiaColors.brandDeep, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        key: const ValueKey('home-notification-badge'),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hero pager — three horizontally swipeable slides sharing one layout:
//   0  This month   net (income − spent) + the month's income/spent/sadaqah
//   1  This year     net for the year + the year's totals
//   2  All time      total net worth + lifetime totals
// Same styling on every slide; only the values and the label/subtitle change.
// The slide the user last had open is restored from HomeHeroPagePref; each
// slide's figures load lazily (a null bucket renders as skeletons) as it is
// swiped to. A horizontal dot indicator floats over the bottom of the swipe
// area. Each page is inset so adjacent slides don't butt together mid-swipe.
// ─────────────────────────────────────────────────────────────────────────────

class _HeroPager extends StatefulWidget {
  final String currency;

  /// Null until the first response — the all-time headline shows a skeleton then.
  final String? netWorthHeadline;
  final int accountCount;
  final HomePeriodTotals? month;
  final HomePeriodTotals? year;
  final HomePeriodTotals? allTime;
  final DebtSummary? debtMonth;
  final DebtSummary? debtYear;
  final DebtSummary? debtAllTime;
  final String monthLabel;
  final String yearLabel;
  final ValueChanged<HomePeriod> onPeriodShown;
  final bool showSadaqah;
  final bool showDebt;
  final VoidCallback? onNetWorthTap;

  const _HeroPager({
    required this.currency,
    required this.netWorthHeadline,
    required this.accountCount,
    required this.month,
    required this.year,
    required this.allTime,
    this.debtMonth,
    this.debtYear,
    this.debtAllTime,
    required this.monthLabel,
    required this.yearLabel,
    required this.onPeriodShown,
    this.showSadaqah = true,
    this.showDebt = true,
    this.onNetWorthTap,
  });

  @override
  State<_HeroPager> createState() => _HeroPagerState();
}

class _HeroPagerState extends State<_HeroPager> {
  late final PageController _controller;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = HomeHeroPagePref.current;
    _controller = PageController(initialPage: _page);
    _controller.addListener(_onScroll);
    // Ask for the restored slide's figures once we're mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onPeriodShown(HomePeriod.forPage(_page));
    });
  }

  void _onScroll() {
    final p = _controller.page?.round() ?? _page;
    if (p == _page) return;
    setState(() => _page = p);
    HomeHeroPagePref.save(p);
    widget.onPeriodShown(HomePeriod.forPage(p));
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(widget.currency, decimalDigits: 2);
    final accountsLine = widget.accountCount == 0
        ? 'No accounts linked yet'
        : 'Across ${widget.accountCount} account'
              '${widget.accountCount == 1 ? '' : 's'} · Updated now';

    // "—" when the server couldn't convert every currency into the reporting
    // currency: the figure would understate reality, so don't show a number.
    String? net(HomePeriodTotals? t) =>
        t == null ? null : (t.incomplete ? '—' : fmt.format(t.net));

    final slides = <Widget>[
      _HeroSlide(
        label: 'Net this month',
        headline: net(widget.month),
        subtitle: widget.monthLabel,
        totals: widget.month,
        debt: widget.debtMonth,
        currencyFmt: fmt,
        currency: widget.currency,
        showSadaqah: widget.showSadaqah,
        showDebt: widget.showDebt,
      ),
      _HeroSlide(
        label: 'Net this year',
        headline: net(widget.year),
        subtitle: widget.yearLabel,
        totals: widget.year,
        debt: widget.debtYear,
        currencyFmt: fmt,
        currency: widget.currency,
        showSadaqah: widget.showSadaqah,
        showDebt: widget.showDebt,
      ),
      _HeroSlide(
        label: 'Total Net Worth',
        headline: widget.netWorthHeadline,
        subtitle: accountsLine,
        debt: widget.debtAllTime,
        totals: widget.allTime,
        currencyFmt: fmt,
        currency: widget.currency,
        showSadaqah: widget.showSadaqah,
        showDebt: widget.showDebt,
        onTap: widget.onNetWorthTap,
      ),
    ];

    return Stack(
      children: [
        PageView(
          controller: _controller,
          physics: const BouncingScrollPhysics(),
          children: [
            for (final slide in slides)
              Padding(
                // Inset each page so the slides keep a gutter between them
                // while dragging instead of sitting edge-to-edge.
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: slide,
              ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 14,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(slides.length, (i) {
                final active = i == _page;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 16 : 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: active ? 0.9 : 0.32),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroSlide extends StatelessWidget {
  final String label;

  /// Null renders a skeleton bar in place of the big figure.
  final String? headline;
  final String subtitle;

  /// Null renders skeleton chips.
  final HomePeriodTotals? totals;

  /// The Debt chip — see `HomeSummary.debtFor` for why this is threaded
  /// per-slide. Null (still loading, or genuinely never fetched) simply
  /// omits the chip rather than reserving space for it; [DebtSummary.hasDebt]
  /// is what actually decides whether it's worth showing once loaded.
  final DebtSummary? debt;
  final NumberFormat currencyFmt;
  final String currency;

  /// Hides the Sadaqah/Debt chips when false — see
  /// `HomeDisplayPrefsProvider`. Debt still only ever shows when there's
  /// actually debt to report (`DebtSummary.hasDebt`); this only adds another
  /// gate on top.
  final bool showSadaqah;
  final bool showDebt;

  /// Opens the net-worth breakdown sheet — only set on the "Total Net Worth"
  /// slide.
  final VoidCallback? onTap;

  const _HeroSlide({
    required this.label,
    required this.headline,
    required this.subtitle,
    required this.totals,
    this.debt,
    required this.currencyFmt,
    required this.currency,
    this.showSadaqah = true,
    this.showDebt = true,
    this.onTap,
  });

  static final TextStyle _headlineStyle = GoogleFonts.fraunces(
    fontSize: 40,
    fontWeight: FontWeight.w300,
    color: Colors.white,
    letterSpacing: -0.5,
  );

  @override
  Widget build(BuildContext context) {
    final loadingChips = totals == null;
    // "—" when a needed currency conversion failed server-side — see net() above.
    // Compact (71.08K) rather than the full form, which overflows the chip's
    // fixed width into an ellipsis for anyone with real income/spend figures.
    String chip(double v) => loadingChips
        ? ''
        : (totals!.incomplete ? '—' : formatCompactAmount(v, currency));
    final headlineColumn = Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.6),
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 8),
        if (headline == null)
          SkeletonText(
            style: _headlineStyle,
            sample: r'$00,000.00',
            color: Colors.white,
            align: Alignment.center,
            widthFactor: 0.68,
            heightFactor: 0.5,
            borderRadius: 10,
            minOpacity: 0.20,
            maxOpacity: 0.45,
          )
        else
          Text(
            headline!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _headlineStyle,
          ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ],
          ],
        ),
      ],
    );
    return Column(
      children: [
        Center(
          child: onTap == null
              ? headlineColumn
              : GestureDetector(
                  onTap: onTap,
                  behavior: HitTestBehavior.opaque,
                  child: headlineColumn,
                ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _StatChip(
                label: 'Income',
                value: chip(totals?.income ?? 0),
                valueColor: const Color(0xFF56C27A),
                isLoading: loadingChips,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatChip(
                label: 'Spent',
                value: chip(totals?.spent ?? 0),
                valueColor: const Color(0xFFF5C242),
                isLoading: loadingChips,
              ),
            ),
            if (showSadaqah) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _StatChip(
                  label: 'Sadaqah',
                  value: chip(totals?.sadaqah ?? 0),
                  valueColor: const Color(0xFFFF7070),
                  isLoading: loadingChips,
                ),
              ),
            ],
            if (showDebt && debt != null && debt!.hasDebt) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _StatChip(
                  label: 'Debt',
                  value: debt!.incomplete
                      ? '—'
                      : formatCompactAmount(debt!.owed, currency),
                  valueColor: const Color(0xFFFF9F5A),
                  caption: (debt!.incomplete || debt!.change == null)
                      ? null
                      : '${debt!.change! >= 0 ? '+' : '-'}'
                            '${formatCompactAmount(debt!.change!.abs(), currency)}',
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final bool isLoading;

  /// A small line under the label — used only by the Debt chip's "+$300"
  /// change-since-period-start figure. Null on every other chip.
  final String? caption;

  const _StatChip({
    required this.label,
    required this.value,
    required this.valueColor,
    this.isLoading = false,
    this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final valueStyle = GoogleFonts.dmMono(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      color: valueColor,
    );
    return GlassOnColor(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      borderRadius: BorderRadius.circular(14),
      baseAlpha: 0.09,
      child: Column(
        children: [
          if (isLoading)
            SkeletonText(
              style: valueStyle,
              sample: r'$0,000',
              color: Colors.white,
              align: Alignment.center,
              widthFactor: 0.82,
              heightFactor: 0.56,
              borderRadius: 5,
              minOpacity: 0.20,
              maxOpacity: 0.45,
            )
          else
            // Scale down rather than ellipsise: a figure that doesn't quite fit
            // (a long currency symbol, a negative) should shrink, never read "€25.7…".
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: valueStyle, maxLines: 1),
            ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(
              caption!,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Quick Actions
// ─────────────────────────────────────────────────────────────────────────────

class QuickActions extends ConsumerWidget {
  final VoidCallback onBillsTap;
  final VoidCallback onBudgetsTap;
  final VoidCallback onGoalsTap;
  final VoidCallback onReportsTap;

  const QuickActions({
    super.key,
    required this.onBillsTap,
    required this.onBudgetsTap,
    required this.onGoalsTap,
    required this.onReportsTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Bills due in the server's look-ahead window — the same count the Upcoming
    // Bills tile prints, so the pill and the tile can never disagree. (Not the
    // listed rows: the server caps those.)
    final billsDue = ref.watch(upcomingBillsProvider.select((s) => s.dueCount));
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(6, 18, 6, 16),
      borderRadius: BorderRadius.circular(24),
      child: Row(
        children: [
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.bills,
              label: 'Bills',
              color: NafiaColors.gold,
              badgeCount: billsDue,
              onTap: onBillsTap,
            ),
          ),
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.budgets,
              label: 'Budgets',
              color: NafiaColors.brand,
              onTap: onBudgetsTap,
            ),
          ),
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.goals,
              label: 'Goals',
              color: context.nc.violet,
              onTap: onGoalsTap,
            ),
          ),
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.reports,
              label: 'Reports',
              color: const Color(0xFF0D9488),
              onTap: onReportsTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  final FeatureIcon feature;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  /// A small gold count on the badge's corner; 0 draws nothing.
  final int badgeCount;

  const _QuickActionItem({
    required this.feature,
    required this.label,
    required this.color,
    this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.92,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              // The count overhangs the badge's corner.
              clipBehavior: Clip.none,
              children: [
                FeatureIconBadge(feature: feature, color: color),
                if (badgeCount > 0)
                  Positioned(
                    top: -5,
                    right: -6,
                    child: _CountPill(count: badgeCount),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: context.nc.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The count on a quick action's badge — gold, ringed in the card's own
/// surface so it reads as sitting on the badge rather than merging into it.
/// Capped at "9+" for display only.
class _CountPill extends StatelessWidget {
  final int count;

  const _CountPill({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('home-bills-count'),
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: NafiaColors.gold,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.nc.surface, width: 2),
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overview — Budgets / Goals / Upcoming Bills, three equally-weighted
// full-width tiles (all three are full-fledged features, so none is styled
// bigger than the others the way the old Budgets-hero-plus-a-side-by-side-row
// layout did). The user can drag any tile by its handle to reorder the
// stack; the order is persisted locally via [HomeBentoOrderPref] so it
// survives an app restart. The drag motion mirrors the Rules screen's
// reorderable list (see `screens/rules_screen.dart`) — an explicit handle
// rather than a whole-tile long-press, since the whole tile is already a tap
// target that navigates to the full screen.
// ─────────────────────────────────────────────────────────────────────────────

/// Vertical gap between overview tiles. Lives here because the reorder
/// `proxyDecorator` needs it to keep its shadow clipped to the tile and out
/// of the gap that rides along in the drag proxy — same reasoning as Rules
/// screen's `_kRuleCardGap`.
const double _kBentoTileGap = 12;

/// A neighbouring tile that moves less than this between two frames counts as
/// standing still. Flutter eases a displaced tile with `easeInOut`, so its very
/// first and very last frames crawl; without a floor those would read as the
/// slide starting or stopping a second time.
const double _kSlideEpsilon = 0.25;

class HomeOverviewBento extends StatefulWidget {
  const HomeOverviewBento({super.key, @visibleForTesting this.tileBuilder});

  /// Stands in for the real tiles, which read providers that reach the network.
  @visibleForTesting
  final Widget Function(HomeBentoTile tile)? tileBuilder;

  @override
  State<HomeOverviewBento> createState() => _HomeOverviewBentoState();
}

class _HomeOverviewBentoState extends State<HomeOverviewBento>
    with SingleTickerProviderStateMixin {
  final List<HomeBentoTile> _order = [...HomeBentoOrderPref.current];

  // ── Drag haptics ──────────────────────────────────────────────────────────
  // A pickup and a drop are just the list's own start/end callbacks. The tick
  // *between* them — a tile making room as the held one passes over it — has no
  // callback: the list keeps its insertion slot private. So rather than
  // re-derive Flutter's slot rule (and drift from it), we watch the effect: when
  // a neighbouring tile starts sliding, the layout has changed, and that is the
  // moment to tick. Tiles are found by GlobalKey; the held one lives in the
  // overlay while it is lifted and is skipped.
  final GlobalKey _listKey = GlobalKey(debugLabel: 'bento-list');
  final Map<HomeBentoTile, GlobalKey> _tileKeys = {
    for (final t in HomeBentoTile.values)
      t: GlobalKey(debugLabel: 'bento-${t.name}'),
  };
  late final Ticker _slideWatcher;
  HomeBentoTile? _held;
  final Map<HomeBentoTile, double> _lastTop = {};
  final Map<HomeBentoTile, int> _lastDirection = {};

  @override
  void initState() {
    super.initState();
    _slideWatcher = createTicker((_) => _watchNeighbours());
  }

  @override
  void dispose() {
    _slideWatcher.dispose();
    super.dispose();
  }

  void _onPickup(int index) {
    HapticFeedback.mediumImpact();
    _held = _order[index];
    _lastDirection.clear();
    _lastTop.clear();
    for (final tile in _order) {
      final top = _topOf(tile);
      if (top != null) _lastTop[tile] = top;
    }
    if (!_slideWatcher.isActive) _slideWatcher.start();
  }

  void _onDrop(int index) {
    _stopWatching();
    HapticFeedback.lightImpact();
  }

  /// Idempotent. Also the only exit for a drag that is cancelled, which the
  /// list reports through no callback at all — see [_DragProxyLifetime].
  void _stopWatching() {
    if (_slideWatcher.isActive) _slideWatcher.stop();
    _held = null;
  }

  /// Where [tile]'s top edge sits inside the list, or null if it can't be read
  /// (not mounted, or currently lifted into the overlay).
  double? _topOf(HomeBentoTile tile) {
    final box = _tileKeys[tile]?.currentContext?.findRenderObject();
    final list = _listKey.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        list is! RenderBox ||
        !box.attached ||
        !list.attached) {
      return null;
    }
    return box.localToGlobal(Offset.zero, ancestor: list).dy;
  }

  void _watchNeighbours() {
    var slid = false;
    for (final tile in _order) {
      if (tile == _held) continue;
      final top = _topOf(tile);
      if (top == null) continue;
      final last = _lastTop[tile];
      _lastTop[tile] = top;
      if (last == null) continue;
      final dy = top - last;
      if (dy.abs() < _kSlideEpsilon) continue;
      // A tile only ever alternates between resting and one tile-height aside,
      // so each new slide runs opposite to its last — a change of direction is
      // a new slide, and steady motion in one direction is the same slide.
      final direction = dy.sign.toInt();
      if (direction != _lastDirection[tile]) slid = true;
      _lastDirection[tile] = direction;
    }
    if (slid) HapticFeedback.selectionClick();
  }

  void _reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    setState(() {
      final tile = _order.removeAt(oldIndex);
      _order.insert(newIndex, tile);
    });
    HomeBentoOrderPref.save(_order);
  }

  Widget _tileFor(HomeBentoTile tile) {
    final override = widget.tileBuilder;
    if (override != null) return override(tile);
    switch (tile) {
      case HomeBentoTile.budgets:
        return const _BudgetsBentoTile();
      case HomeBentoTile.goals:
        return const _GoalsBentoTile();
      case HomeBentoTile.bills:
        return const _BillsBentoTile();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      key: _listKey,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      buildDefaultDragHandles: false,
      itemCount: _order.length,
      onReorder: _reorder,
      onReorderStart: _onPickup,
      onReorderEnd: _onDrop,
      // Lift the dragged tile onto a shadowed proxy instead of the default
      // bare white Material flash — same treatment as Rules screen's
      // ReorderableListView, just against this screen's own tile radius/gap.
      proxyDecorator: (child, index, animation) {
        return _DragProxyLifetime(
          onGone: _stopWatching,
          child: AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (context, c) {
              final t = Curves.easeOut.transform(animation.value);
              return Transform.scale(
                scale: 1 + 0.02 * t,
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      bottom: _kBentoTileGap,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16 * t),
                              blurRadius: 18 * t,
                              offset: Offset(0, 6 * t),
                            ),
                          ],
                        ),
                      ),
                    ),
                    c!,
                  ],
                ),
              );
            },
          ),
        );
      },
      itemBuilder: (context, i) {
        final tile = _order[i];
        return Padding(
          key: ValueKey(tile),
          padding: const EdgeInsets.only(bottom: _kBentoTileGap),
          // Long-press anywhere on the tile starts the drag — no visible
          // handle. A plain ReorderableDragStartListener would start a drag
          // on the very first pixel of movement and beat the tile's own tap
          // navigation to the arena; the "Delayed" variant waits out a
          // long-press first, so a quick tap still opens the full screen and
          // only a held touch picks the tile up.
          child: ReorderableDelayedDragStartListener(
            index: i,
            child: KeyedSubtree(key: _tileKeys[tile], child: _tileFor(tile)),
          ),
        );
      },
    );
  }
}

/// Reports when a drag's lifted proxy leaves the overlay.
///
/// `onReorderEnd` covers a normal release, but a drag that is *cancelled* (the
/// system takes the touch) reports nothing — the list just drops its overlay
/// entry. The proxy being disposed is the one signal both endings share, so the
/// haptic watcher hangs its shutdown on it rather than trusting the callbacks
/// alone and risking a ticker that burns frames until the screen is closed.
class _DragProxyLifetime extends StatefulWidget {
  const _DragProxyLifetime({required this.onGone, required this.child});

  final VoidCallback onGone;
  final Widget child;

  @override
  State<_DragProxyLifetime> createState() => _DragProxyLifetimeState();
}

class _DragProxyLifetimeState extends State<_DragProxyLifetime> {
  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    widget.onGone();
    super.dispose();
  }
}

/// Shared chrome for a bento tile: icon badge + title + chevron header, then
/// tile-specific [child] content. The whole tile is one tap target that
/// navigates to the relevant full screen; a long-press instead starts a
/// reorder drag (see `ReorderableDelayedDragStartListener` in
/// [HomeOverviewBento]).
class _BentoTile extends StatelessWidget {
  final VoidCallback onTap;
  final FeatureIcon feature;
  final Color iconColor;
  final String label;
  final Widget child;

  const _BentoTile({
    required this.onTap,
    required this.feature,
    required this.iconColor,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      tint: iconColor,
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                FeatureIconBadge(
                  feature: feature,
                  color: iconColor,
                  size: 34,
                  iconSize: 20,
                  borderRadius: BorderRadius.circular(10),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.nc.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// The headline figure on every overview tile — one scale, so Budgets, Goals
/// and Upcoming Bills read as siblings.
TextStyle _tileFigureStyle(BuildContext context) => GoogleFonts.fraunces(
  fontSize: 24,
  fontWeight: FontWeight.w600,
  color: context.nc.textPrimary,
  letterSpacing: -0.3,
);

TextStyle _tileCaptionStyle(BuildContext context) =>
    TextStyle(fontSize: 12, color: context.nc.textSecondary);

// ── Budgets tile ─────────────────────────────────────────────────────────────

class _BudgetsBentoTile extends ConsumerWidget {
  const _BudgetsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(topBudgetsProvider);
    final overview = state.overview;
    final showSkeleton = state.isLoading && overview.budgets.isEmpty;

    void open() => context.push('/budget').then((_) {
      if (ref.read(budgetsProvider.notifier).consumeMutated()) {
        ref.invalidate(topBudgetsProvider);
      }
    });

    // Nothing to show is a slot to fill, not a tile of grey filler.
    if (!showSkeleton && state.error == null && overview.budgets.isEmpty) {
      return _GhostTile(
        feature: FeatureIcon.budgets,
        color: NafiaColors.brand,
        title: 'Create your first budget',
        subtitle: 'Set a limit, watch your pace.',
        onTap: open,
      );
    }

    return _BentoTile(
      onTap: open,
      feature: FeatureIcon.budgets,
      iconColor: NafiaColors.brand,
      label: 'Budgets',
      child: showSkeleton
          ? const _BudgetsBentoSkeleton()
          : state.error != null && overview.budgets.isEmpty
          ? const _SnapshotEmptyState(
              icon: Icons.error_outline_rounded,
              label: 'Could not load budgets.',
            )
          : _BudgetsBentoContent(
              overview: overview,
              currencyCode: ref.watch(primaryCurrencyProvider),
            ),
    );
  }
}

class _BudgetsBentoContent extends StatelessWidget {
  final BudgetOverview overview;
  final String currencyCode;

  const _BudgetsBentoContent({
    required this.overview,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    // A total that is missing an unconvertible amount understates — blank it
    // rather than print a number that silently ignores spending.
    final incomplete = overview.incomplete;
    final pct = !incomplete && overview.totalBudgeted > 0
        ? (overview.totalSpent / overview.totalBudgeted).clamp(0.0, 1.0)
        : 0.0;
    // Home's budget snapshot is always the current month (fetchTopBudgets
    // takes no year/month — it defaults server-side to "now"), so pace
    // projection is always meaningful here.
    final pace = MonthPace.forMonth(DateTime.now());
    final ringColor = colorForBudgetStatus(
      context,
      budgetStatusFor(
        spent: overview.totalSpent,
        limit: overview.totalBudgeted,
        pace: pace,
      ),
    );
    final currFmt = currencyFormatFor(currencyCode, decimalDigits: 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    incomplete ? '—' : currFmt.format(overview.totalSpent),
                    style: _tileFigureStyle(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'of ${currFmt.format(overview.totalBudgeted)} this month',
                    style: _tileCaptionStyle(context),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ProgressRing(
              value: pct,
              size: 58,
              strokeWidth: 6,
              color: ringColor,
              label: incomplete ? '—' : '${(pct * 100).round()}%',
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (int i = 0; i < overview.budgets.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _BudgetBarRow(
            budget: overview.budgets[i],
            currencyCode: currencyCode,
            pace: pace,
          ),
        ],
        if (overview.totalCount > overview.budgets.length) ...[
          const SizedBox(height: 12),
          Text(
            '+${overview.totalCount - overview.budgets.length} more budgets',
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

/// One budget: its name and "spent / limit", then the shared
/// [BudgetProgressBar] (always brand blue — status shows through the numbers,
/// not the bar; see `colorForBudgetStatus`).
class _BudgetBarRow extends StatelessWidget {
  final BudgetWithSpending budget;
  final String currencyCode;
  final MonthPace pace;

  const _BudgetBarRow({
    required this.budget,
    required this.currencyCode,
    required this.pace,
  });

  @override
  Widget build(BuildContext context) {
    final status = budgetStatusFor(
      spent: budget.spent,
      limit: budget.monthlyLimit,
      pace: pace,
    );
    final currFmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final spentLabel = budget.spentIncomplete
        ? '—'
        : currFmt.format(budget.spent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                budget.categoryName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$spentLabel / ${currFmt.format(budget.monthlyLimit)}',
              style: GoogleFonts.dmMono(
                fontSize: 11.5,
                color: !budget.spentIncomplete && status == BudgetStatus.over
                    ? context.nc.negative
                    : context.nc.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        BudgetProgressBar(
          spent: budget.spentIncomplete ? 0 : budget.spent,
          limit: budget.monthlyLimit,
          height: 6,
        ),
      ],
    );
  }
}

class _BudgetsBentoSkeleton extends StatefulWidget {
  const _BudgetsBentoSkeleton();

  @override
  State<_BudgetsBentoSkeleton> createState() => _BudgetsBentoSkeletonState();
}

class _BudgetsBentoSkeletonState extends State<_BudgetsBentoSkeleton>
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 110,
                          height: 22,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 140,
                          height: 11,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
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
                      width: 60,
                      height: 10,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(6),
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

// ── Goals tile ───────────────────────────────────────────────────────────────

class _GoalsBentoTile extends ConsumerWidget {
  const _GoalsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalsProvider);
    final showSkeleton = state.isLoading && state.goals.isEmpty;
    final topGoals = state.goals.take(3).toList();
    void open() => context.push('/goals');

    if (!showSkeleton && state.error == null && topGoals.isEmpty) {
      return _GhostTile(
        feature: FeatureIcon.goals,
        color: context.nc.violet,
        title: 'Start a savings goal',
        subtitle: 'Hajj, a home or a rainy day — inshaAllah.',
        onTap: open,
      );
    }

    return _BentoTile(
      onTap: open,
      feature: FeatureIcon.goals,
      iconColor: context.nc.violet,
      label: 'Goals',
      child: showSkeleton
          ? const _GoalsBentoSkeleton()
          : state.error != null && topGoals.isEmpty
          ? const _SnapshotEmptyState(
              icon: Icons.error_outline_rounded,
              label: 'Could not load goals.',
            )
          : _GoalsBentoContent(
              goals: topGoals,
              totalSaved: state.totalSaved,
              totalSavedIncomplete: state.totalSavedIncomplete,
              totalGoalsCount: state.goals.length,
              currency: ref.watch(primaryCurrencyProvider),
            ),
    );
  }
}

class _GoalsBentoContent extends StatelessWidget {
  final List<Goal> goals;
  final double totalSaved;

  /// A goal's converted total couldn't be fully computed — [totalSaved] then
  /// understates, so the headline shows `—`.
  final bool totalSavedIncomplete;
  final int totalGoalsCount;

  /// The user's reporting currency — [totalSaved] is server-converted into it.
  final String currency;

  const _GoalsBentoContent({
    required this.goals,
    required this.totalSaved,
    required this.totalSavedIncomplete,
    required this.totalGoalsCount,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final currFmt = currencyFormatFor(currency, decimalDigits: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          totalSavedIncomplete ? '—' : currFmt.format(totalSaved),
          style: _tileFigureStyle(context),
        ),
        const SizedBox(height: 2),
        Text(
          totalGoalsCount == 1
              ? 'saved toward 1 goal'
              : 'saved across $totalGoalsCount goals',
          style: _tileCaptionStyle(context),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final g in goals) Expanded(child: _GoalMiniRing(goal: g)),
          ],
        ),
      ],
    );
  }
}

class _GoalMiniRing extends StatelessWidget {
  final Goal goal;

  const _GoalMiniRing({required this.goal});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ProgressRing(
          value: goal.incomplete ? 0 : goal.progress,
          size: 54,
          strokeWidth: 5,
          color: context.nc.violet,
          label: goal.emoji,
          labelFontSize: 20,
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            goal.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          goal.incomplete ? '—' : '${(goal.progress * 100).round()}%',
          style: GoogleFonts.dmMono(fontSize: 11.5, color: context.nc.violet),
        ),
      ],
    );
  }
}

class _GoalsBentoSkeleton extends StatefulWidget {
  const _GoalsBentoSkeleton();

  @override
  State<_GoalsBentoSkeleton> createState() => _GoalsBentoSkeletonState();
}

class _GoalsBentoSkeletonState extends State<_GoalsBentoSkeleton>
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
                width: 90,
                height: 10,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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

// ─────────────────────────────────────────────────────────────────────────────
// Islamic Finance Tools
// ─────────────────────────────────────────────────────────────────────────────

class IslamicToolsRow extends ConsumerWidget {
  const IslamicToolsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeSummaryProvider);
    final amanah = ref.watch(amanahSummaryProvider);
    final amana = _amanaFigure(amanah);
    final sadaqah = _sadaqahFigure(home);

    // The tiles share one height: a tool with no figure (Zakat) must not sit
    // shorter than its neighbours, so each card stretches and anchors its well low.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _IslamicToolCard(
              feature: FeatureIcon.amana,
              title: 'Amana',
              figure: amana,
              color: context.nc.violet,
              onTap: () => context.go('/deen'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _IslamicToolCard(
              feature: FeatureIcon.sadaqah,
              title: 'Sadaqah',
              figure: sadaqah,
              color: NafiaColors.gold,
              // Donating is a write flow end to end — a lapsed user is sent to renew.
              onTap: guardedWrite(
                ref,
                context,
                () => context.push('/donate/masjid'),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _IslamicToolCard(
              feature: FeatureIcon.zakat,
              title: 'Zakat',
              // No zakat figure exists yet (the calculator is not built), so the
              // tile makes no claim about one — it just says what it does.
              figure: const _ToolFigure.label('Calculate'),
              color: const Color(0xFF0D9488),
              onTap: () => context.push('/insights/zakat'),
            ),
          ),
        ],
      ),
    );
  }

  /// The net of the Deen tab's open debts and loans, from the server, in the
  /// reporting currency: what you owe, or what is owed to you. A skeleton until the
  /// first response; a dash if it failed or couldn't be converted.
  static _ToolFigure _amanaFigure(AmanahSummaryState st) {
    final s = st.summary;
    if (s == null) {
      return st.error != null
          ? const _ToolFigure.value('—', 'net position')
          : const _ToolFigure.loading();
    }
    if (s.incomplete) return const _ToolFigure.value('—', 'net position');
    if (s.net.abs() < 0.005)
      return const _ToolFigure.value('None', 'outstanding');
    final amount = formatCompactAmount(s.net.abs(), s.currency);
    return _ToolFigure.value(amount, s.net < 0 ? 'you owe' : 'owed to you');
  }

  /// Sadaqah given this month, in the reporting currency — sent with every hero
  /// slide, so it doesn't depend on which one is showing. A skeleton while the
  /// summary is in flight; a dash if it failed or couldn't be converted.
  static _ToolFigure _sadaqahFigure(HomeSummaryState st) {
    final m = st.summary.sadaqahThisMonth;
    if (m == null) {
      final inFlight =
          st.isLoading ||
          st.pending.isNotEmpty ||
          (st.lastFetchedAt == null && st.error == null);
      return inFlight
          ? const _ToolFigure.loading()
          : const _ToolFigure.value('—', 'this month');
    }
    if (m.incomplete) return const _ToolFigure.value('—', 'this month');
    final currency = st.summary.currency;
    final value = m.amount == 0
        ? '${currencySymbolFor(currency)}0'
        : formatCompactAmount(m.amount, currency);
    return _ToolFigure.value(value, 'this month');
  }
}

/// What a tool tile's well shows: a skeleton while its figure loads, a figure with
/// its caption, or (for a tool with no figure yet) a label alone.
class _ToolFigure {
  final bool isLoading;
  final String? value;
  final String caption;

  const _ToolFigure.loading() : isLoading = true, value = null, caption = '';
  const _ToolFigure.value(String this.value, this.caption) : isLoading = false;
  const _ToolFigure.label(this.caption) : isLoading = false, value = null;
}

/// A tool on Home: its glyph, its name, and a live figure in a tinted well, so
/// the tile says something before it is tapped.
class _IslamicToolCard extends StatelessWidget {
  final FeatureIcon feature;
  final String title;
  final _ToolFigure figure;
  final Color color;
  final VoidCallback? onTap;

  const _IslamicToolCard({
    required this.feature,
    required this.title,
    required this.figure,
    required this.color,
    this.onTap,
  });

  static TextStyle _valueStyle(Color color) => GoogleFonts.dmMono(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: color,
  );

  static const TextStyle _captionStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final captionStyle = _captionStyle.copyWith(
      color: context.nc.textSecondary,
    );
    return GlassCard(
      onTap: onTap,
      tint: color,
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FeatureGlyph(feature: feature, color: color, size: 34),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
          // Soaks up any slack when a neighbour is taller, so wells line up.
          const Spacer(),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.16 : 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: figure.isLoading
                // The same two lines a loaded figure occupies, so nothing jumps.
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonText(
                        style: _valueStyle(color),
                        sample: r'$00.0K',
                        color: color,
                        widthFactor: 0.9,
                        minOpacity: 0.18,
                        maxOpacity: 0.4,
                      ),
                      const SizedBox(height: 1),
                      SkeletonText(
                        style: captionStyle,
                        sample: 'owed to you',
                        color: color,
                        widthFactor: 0.8,
                        minOpacity: 0.18,
                        maxOpacity: 0.4,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A long figure shrinks rather than ellipsising.
                      if (figure.value != null) ...[
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            figure.value!,
                            maxLines: 1,
                            style: _valueStyle(color),
                          ),
                        ),
                        const SizedBox(height: 1),
                      ],
                      Text(
                        figure.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: figure.value != null
                            ? captionStyle
                            : TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: color,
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

// ─────────────────────────────────────────────────────────────────────────────
// Section header + empty-slot tile
// ─────────────────────────────────────────────────────────────────────────────

/// A titled section on Home: a small gold khatam and a heading — in place of
/// the 11px letter-spaced grey caps, which were the page's lowest-contrast text.
class HomeSectionHeader extends StatelessWidget {
  final String title;

  const HomeSectionHeader(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // As tall as the heading's type size — drawn smaller it reads as a
          // bullet that has slipped off the line.
          // The extra 2px of top padding is a 1px optical nudge: the letters' visual
          // centre sits a little below the centre of their line box.
          const ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.only(top: 2),
              child: CustomPaint(
                size: Size.square(_kTitleSize),
                painter: _KhatamPainter(NafiaColors.gold),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            // A tight line box, split evenly above and below the glyphs. The font's
            // default box carries extra space above the text, so centring the khatam
            // on it left the mark riding high; this centres it on the letters.
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: true,
              applyHeightToLastDescent: true,
              leadingDistribution: TextLeadingDistribution.even,
            ),
            style: TextStyle(
              fontSize: _kTitleSize,
              height: 1.0,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// The section heading's type size, which the khatam beside it matches.
const double _kTitleSize = 15;

/// The eight-pointed khatam, as sixteen alternating outer / inner vertices.
class _KhatamPainter extends CustomPainter {
  final Color color;

  const _KhatamPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2;
    final inner = outer * 0.62;
    final path = Path();
    for (var i = 0; i < 16; i++) {
      final a = math.pi / 8 * i - math.pi / 2;
      final r = i.isOdd ? inner : outer;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_KhatamPainter old) => old.color != color;
}

/// A tile with nothing to show yet: a dashed slot that names what would go
/// there and how to start, in place of a full tile of grey filler.
class _GhostTile extends StatelessWidget {
  final FeatureIcon feature;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _GhostTile({
    required this.feature,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return PressableScale(
      onTap: onTap,
      child: CustomPaint(
        foregroundPainter: _DashedRRectPainter(
          color: nc.textMuted.withValues(alpha: 0.5),
          radius: 22,
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: nc.surface.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              FeatureIconBadge(
                feature: feature,
                color: color,
                size: 48,
                borderRadius: BorderRadius.circular(14),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: nc.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: nc.brandAccent.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.add_rounded, size: 18, color: nc.brandAccent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRRectPainter({required this.color, required this.radius});

  static const double _dash = 6;
  static const double _gap = 5;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 1.5;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final path = Path()..addRRect(RRect.fromRectXY(rect, radius, radius));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}
