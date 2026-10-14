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
import '../../providers/deen_tab_request_provider.dart';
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

part 'home_widgets/header.dart';
part 'home_widgets/quick_actions.dart';
part 'home_widgets/budgets_tile.dart';
part 'home_widgets/goals_tile.dart';
part 'home_widgets/upcoming_bills_tile.dart';
part 'home_widgets/islamic_finance_tools.dart';
part 'home_widgets/section_header.dart';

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
