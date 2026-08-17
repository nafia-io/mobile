import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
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
                  const SizedBox(height: 20),
                  // ── Quick Actions ────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: QuickActions(
                      onTransactionsTap: () => context.go('/wallet'),
                      onGoalsTap: () => context.push('/goals'),
                      onAccountsTap: () => context.push('/accounts'),
                    ),
                  ),
                  // ── Upcoming Sadaqah (round-ups) ────────────────────────────
                  // No SizedBox around this — the banner is invisible (zero
                  // height, zero margin) until it has something to show, so it
                  // must own its own spacing or a hidden banner would still
                  // leave a gap between Quick Actions and the section below.
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: UpcomingSadaqahBanner(),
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
                  // ── Upcoming Bills ─────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _SectionHeader(
                      title: 'Upcoming Bills',
                      onTap: () => context.go('/insights?tab=recurring'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: UpcomingBills(),
                  ),
                  const SizedBox(height: 24),
                  // ── Budget Snapshot ─────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _SectionHeader(
                      title: 'Budgets',
                      onTap: () => context.push('/budget'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: BudgetSnapshotCard(),
                  ),
                  const SizedBox(height: 24),
                  // ── Goals Snapshot ───────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _SectionHeader(
                      title: 'Goals',
                      onTap: () => context.push('/goals'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: GoalsSnapshotCard(),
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

// ─────────────────────────────────────────────────────────────────────────────
// Section header: title + trailing chevron (replaces a separate "See all" link)
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onTap;

  const _SectionHeader({required this.title, this.onTap});

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            // Explicit height strips the ambient line-height the theme's
            // Plus Jakarta Sans TextTheme applies, which otherwise adds
            // asymmetric leading above/below the glyphs and throws off
            // centering against the icon's tight bounding box.
            height: 1.0,
            color: context.nc.textPrimary,
          ),
        ),
        Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: context.nc.textMuted,
        ),
      ],
    );
    if (onTap == null) return row;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: row,
    );
  }
}
