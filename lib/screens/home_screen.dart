import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/notifications_provider.dart';
import '../providers/review_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/home_display_prefs_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/roundups_provider.dart';
import '../providers/clock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/upcoming_bills_provider.dart';
import '../services/push/notification_priming_service.dart';
import '../services/push/push_service.dart';
import '../services/timezone_service.dart';
import '../widgets/notifications/notification_priming_sheet.dart';
import '../widgets/accounts/net_worth_breakdown_sheet.dart';
import '../widgets/home/home_widgets.dart';
import '../widgets/home/home_notification_stack.dart';
import '../widgets/home/quick_settings_sheet.dart';
import '../widgets/navigation/scaffold_with_nav_bar.dart';
import '../widgets/navigation/snap_collapsing_header.dart';
import '../widgets/home/subscription_blocked_banner.dart';
import '../widgets/home/sync_status_banner.dart';
import '../providers/sync_status_provider.dart';
import '../services/subscription_ended_prompt.dart';
import '../providers/subscription_provider.dart';
import '../widgets/top_toast.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Home Screen
// ─────────────────────────────────────────────────────────────────────────────

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      if (ref.read(homeSummaryProvider).isStale) {
        ref.read(homeSummaryProvider.notifier).fetch();
      }
      if (ref.read(upcomingBillsProvider).isStale) {
        ref.read(upcomingBillsProvider.notifier).fetch();
      }
      // Independent of the rest of this screen's data — never awaited, never
      // blocks initial paint. The banner itself stays invisible until this
      // resolves and only then fades/slides in (no skeleton).
      ref.read(roundUpsProvider.notifier).fetchOverview();

      // One cheap reading of where bank data stands: if a sync is running (or finished while
      // Home wasn't on screen) this is what notices, shows the indicator, and refreshes. Never
      // awaited, never blocks paint.
      unawaited(ref.read(syncStatusProvider.notifier).check());

      // Joins the splash's request if it is still in flight; a sign-in that
      // skipped the splash starts it here. Never awaited.
      unawaited(ref.read(reviewQueueProvider.notifier).warmUp());

      // Fire-and-forget, once per signed-in account (see
      // NotificationPrimingService) — never blocks or delays the rest of
      // this screen. Only shows when the OS has never been asked at all,
      // so it can never re-spend iOS's one-time permission prompt.
      unawaited(_maybeShowNotificationPriming());

      // Once per lapse: the first app open after a subscription ends pops the
      // renewal screen. Thereafter it's only reachable via the Home banner.
      if (mounted) {
        unawaited(
          SubscriptionEndedPrompt.maybeShow(
            context,
            ref.read(subscriptionProvider),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Coming back from background: the clock (and possibly the calendar
      // month) may have moved on. isStale already accounts for a month
      // rollover, so this refreshes the chips when returning after midnight.
      //
      // Re-resolve the timezone too — the user may have travelled or crossed a
      // DST boundary while backgrounded, and every request's X-Timezone header
      // reads from this cache. Fire-and-forget; it never throws.
      unawaited(TimeZoneService.refresh());
      if (ref.read(homeSummaryProvider).isStale) {
        ref.read(homeSummaryProvider.notifier).fetch();
      }
    }
  }

  Future<void> _maybeShowNotificationPriming() async {
    final userId = ref.read(authProvider).value?.userId;
    if (userId == null) return;
    if (await NotificationPrimingService.hasBeenShown(userId)) return;
    if (await PushService.currentStatus() !=
        NotificationPermissionResult.notDetermined) {
      await NotificationPrimingService.markShown(userId);
      return;
    }
    await NotificationPrimingService.markShown(userId);
    if (!mounted) return;
    final result = await showNotificationPrimingSheet(context);
    // Only an explicit "Not now" gets a confirmation — a swipe/backdrop
    // dismiss wasn't a deliberate choice worth acknowledging back to the
    // user, and an Enable-then-OS-denied already got the OS's own dialog
    // as feedback.
    if (result == NotificationPrimingResult.declined && mounted) {
      showTopToast(
        context,
        message:
            "We won't ask again — you can turn on notifications anytime in Settings.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // The review deck is never opened on the app's own initiative — only a tap
    // on its push notification, or on the server-owned "to review" home card
    // (see HomeNotificationStack), opens `/review`.
    ref.listen(clockDayProvider, (_, _) {
      if (ref.read(homeSummaryProvider).isStale) {
        ref.read(homeSummaryProvider.notifier).fetch();
      }
    });
    // A failed currency conversion blanks the affected hero figures to "—" (net
    // worth via HomeCollapsingHeader._netWorthDisplay, the period chips via the
    // server's `incomplete` flag). This toast is what names the currencies and
    // says why, since the "—" itself can't.
    ref.listen(homeSummaryProvider, (prev, next) {
      if (next.isLoading || next.lastFetchedAt == null) return;
      final missing = next.summary.netWorthUnconvertible.keys.toList()..sort();
      if (missing.isEmpty) return;
      final prevMissing =
          (prev?.summary.netWorthUnconvertible.keys.toList() ?? <String>[])
            ..sort();
      // Only when the unconvertible set first appears or changes — not on every
      // 60s refetch that returns the same still-unconvertible currencies.
      if (missing.join(',') == prevMissing.join(',')) return;
      showTopToast(
        context,
        message:
            "Couldn't convert ${missing.join(', ')} to "
            "${next.summary.currency} right now — your total may be understated.",
      );
    });
    final homeSummary = ref.watch(homeSummaryProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Matches the header gradient's bottom-most color, so the sliver of
    // background that peeks through the rounded card's top corners reads as
    // a continuation of the header rather than a mismatched lighter blue.
    final headerBottomColor = isDark
        ? NafiaGradients.brandDark.colors.last
        : NafiaGradients.brand.colors.last;

    return Scaffold(
      backgroundColor: headerBottomColor,
      // The header collapses/expands on a controlled animation, triggered
      // (never dragged) by a swipe: up while expanded starts the collapse
      // immediately regardless of distance/speed; once collapsed the body
      // scrolls normally, and pulling past its own top re-expands the
      // header. The body stays fully interactive (buttons work) in every
      // state — SnapCollapsingHeader locks only its scroll physics, never
      // pointer routing. See its own doc comment for why.
      body: SnapCollapsingHeader(
        expandedExtent: HomeCollapsingHeader.expandedHeight(context),
        collapsedExtent: HomeCollapsingHeader.collapsedHeight(context),
        headerBuilder: (context, t) => HomeCollapsingHeader(
          netWorth: homeSummary.summary.netWorth,
          currency: homeSummary.summary.currency,
          netWorthByCurrency: homeSummary.summary.netWorthByCurrency,
          netWorthUnconvertible: homeSummary.summary.netWorthUnconvertible,
          accountCount: homeSummary.summary.accountCount,
          netWorthKnown: homeSummary.summary.hasNetWorth,
          month: homeSummary.summary.month,
          year: homeSummary.summary.year,
          allTime: homeSummary.summary.allTime,
          debtMonth: homeSummary.summary.debtMonth,
          debtYear: homeSummary.summary.debtYear,
          debtAllTime: homeSummary.summary.debtAllTime,
          // Device clock -> the period boundaries the user actually sees;
          // the server buckets the same way from the X-Timezone header.
          monthLabel: DateFormat('MMMM yyyy').format(DateTime.now()),
          yearLabel: '${DateTime.now().year}',
          onPeriodShown: (p) =>
              ref.read(homeSummaryProvider.notifier).fetchPeriod(p),
          t: t,
          unreadCount: ref.watch(unreadNotificationCountProvider),
          onNotificationTap: () => context.push('/notifications'),
          onProfileTap: () => context.push('/settings'),
          onQuickSettingsTap: () => showQuickSettingsSheet(context),
          showSadaqah: ref.watch(homeDisplayPrefsProvider).showSadaqah,
          showDebt: ref.watch(homeDisplayPrefsProvider).showDebt,
          onNetWorthTap: () => showNetWorthBreakdownSheet(context),
        ),
        bodyBuilder: (context, physics) => Container(
          decoration: BoxDecoration(
            color: context.nc.scaffold,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SingleChildScrollView(
            // `physics` must be applied here — it's what lets
            // SnapCollapsingHeader freeze scrolling for the tail end of a
            // collapse-triggering gesture without blocking pointer events
            // (and thus buttons) anywhere in this body.
            physics: physics,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                // ── Notifications ───────────────────────────────────────────
                // Above Quick Actions so anything the server has decided to
                // say is the first thing seen under the header, not buried
                // below the action row. No SizedBox around this — the deck is
                // invisible (zero height, zero margin) until it has something
                // to show, so it must own its own bottom spacing or an empty
                // deck would still leave a gap above Quick Actions.
                // Outranks anything the server has to say — a lapsed user's first
                // signal, above the notification deck.
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: SubscriptionBlockedBanner(),
                ),
                // Transient client state (not a server-owned card), so it sits apart from the
                // deck: "your numbers are still filling in", gone once they have.
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: SyncStatusBanner(),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: HomeNotificationStack(),
                ),
                // ── Quick Actions ────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: QuickActions(
                    onBillsTap: () => context.push('/recurring'),
                    onBudgetsTap: () {
                      context.push('/budget').then((_) {
                        if (ref
                            .read(budgetsProvider.notifier)
                            .consumeMutated()) {
                          ref.invalidate(topBudgetsProvider);
                        }
                      });
                    },
                    onGoalsTap: () => context.push('/goals'),
                    onReportsTap: () => context.go('/insights'),
                  ),
                ),
                const SizedBox(height: 24),
                // ── Islamic Finance Tools ──────────────────────────────────
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'ISLAMIC FINANCE TOOLS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: context.nc.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: IslamicToolsRow(),
                ),
                const SizedBox(height: 24),
                // ── Overview: Budgets, Goals, Upcoming Bills ────────────────
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'OVERVIEW',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: context.nc.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: HomeOverviewBento(),
                ),
                // Was a flat `SizedBox(height: 110)` — close enough on most
                // devices to clear the floating nav pill, but not derived
                // from it, so a taller bottom safe-area inset than assumed
                // could leave the last bento tile sitting behind the bar.
                SizedBox(height: context.navBarClearance + 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
