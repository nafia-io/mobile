import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
import '../widgets/navigation/swipeable_tab_view.dart';
import '../widgets/insights/snapshots_tab.dart';
import '../widgets/insights/recurring_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Insights Screen  (Snapshots + Recurring tabs)
// ─────────────────────────────────────────────────────────────────────────────

class InsightsScreen extends ConsumerStatefulWidget {
  final int initialTab;

  const InsightsScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  late int _tab = widget.initialTab;

  static const _tabs = ['Snapshots', 'Recurring'];

  @override
  void initState() {
    super.initState();
    // Both tabs below gate on `accountsState` to decide whether to show a
    // "connect an account" placeholder — accounts are normally already warm
    // from StartupPrefetch by the time Insights opens, but a user who lands
    // here first (never having visited Wallet) needs this fallback, same
    // reasoning as WalletScreen's own didChangeDependencies fetch.
    Future.microtask(() {
      final accts = ref.read(accountsProvider);
      if (!accts.isLoading && accts.isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
    });
  }

  @override
  void didUpdateWidget(covariant InsightsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      setState(() => _tab = widget.initialTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);

    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: CollapsingScrollHeader(
        // The header only travels ~66px (expandedContentHeight -
        // collapsedContentHeight), so tying the full collapse to just 90px
        // of scroll made it finish almost as soon as a scroll gesture
        // started — reading as a snap rather than a gradual collapse.
        // Stretching it over more scroll distance spreads the same motion
        // across a fuller, more natural swipe.
        collapseExtent: 240,
        expandedExtent: PageTabHeader.expandedHeight(context),
        collapsedExtent: PageTabHeader.collapsedHeight(context),
        resetSignal: _tab,
        headerBuilder: (context, t) => PageTabHeader(
          title: 'Insights',
          tabs: _tabs,
          selectedIndex: _tab,
          t: t,
          onChanged: (i) => setState(() => _tab = i),
        ),
        child: ColoredBox(
          color: context.nc.scaffold,
          child: SwipeableTabView(
            selectedIndex: _tab,
            onChanged: (i) => setState(() => _tab = i),
            children: [
              SnapshotsTab(accountsState: accountsState),
              RecurringTab(accountsState: accountsState),
            ],
          ),
        ),
      ),
    );
  }
}
