import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/budgets_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/roundups_provider.dart';
import '../providers/upcoming_bills_provider.dart';
import '../widgets/home/home_widgets.dart';
import '../widgets/home/upcoming_sadaqah_banner.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Home Screen
// ─────────────────────────────────────────────────────────────────────────────

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final homeSummary = ref.watch(homeSummaryProvider);
    final isLoading =
        homeSummary.isLoading || homeSummary.lastFetchedAt == null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Matches the header gradient's bottom-most color, so the sliver of
    // background that peeks through the rounded card's top corners reads as
    // a continuation of the header rather than a mismatched lighter blue.
    final headerBottomColor = isDark
        ? NafiaGradients.brandDark.colors.last
        : NafiaGradients.brand.colors.last;

    return Scaffold(
      backgroundColor: headerBottomColor,
      // NestedScrollView drives the header collapse and the page scroll off
      // one coordinated offset: dragging first collapses the pinned header
      // (net worth + chips shrink away, logo/icons bar stays put), and only
      // once fully collapsed does the same drag start scrolling the page
      // content beneath it — not both at once.
      body: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverPersistentHeader(
            pinned: true,
            delegate: HomeHeaderSliverDelegate(
              topPadding: MediaQuery.paddingOf(context).top,
              netWorth: homeSummary.summary.netWorth,
              accountCount: homeSummary.summary.accountCount,
              income: homeSummary.summary.income,
              spent: homeSummary.summary.expenses,
              sadaqah: homeSummary.summary.sadaqah,
              isLoading: isLoading,
              onNotificationTap: () {},
              onProfileTap: () => context.push('/settings'),
            ),
          ),
        ],
        // The rounded-top shell is a fixed backdrop, separate from the
        // scrollable content — so its corners always sit right below the
        // header (never scroll away with the content), giving the sense
        // that this section stays pulled up against the header as you
        // scroll, rather than being one card that scrolls off-screen.
        body: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: context.nc.scaffold,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
              ),
            ),
            SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  // ── Upcoming Sadaqah (round-ups) ────────────────────────────
                  // Above Quick Actions so a scheduled charge is the first
                  // thing seen under the header, not buried below the action
                  // row. No SizedBox around this — the banner is invisible
                  // (zero height, zero margin) until it has something to
                  // show, so it must own its own bottom spacing or a hidden
                  // banner would still leave a gap above Quick Actions.
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: UpcomingSadaqahBanner(),
                  ),
                  // ── Quick Actions ────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: QuickActions(
                      onTransactionsTap: () => context.go('/wallet'),
                      onGoalsTap: () => context.push('/goals?action=add'),
                      onAccountsTap: () => context.push('/accounts'),
                      onBudgetTap: () => context
                          .push('/budget?action=add')
                          .then((_) => ref.invalidate(topBudgetsProvider)),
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
                  const SizedBox(height: 110),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
