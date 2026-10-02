import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../widgets/insights/recurring_tab.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/navigation/back_title_header.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
import '../widgets/navigation/swipeable_tab_view.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Recurring Screen  (Upcoming + All tabs)
//
// The "Active Subscriptions" list used to be the 4th tab on the Reports
// screen (`/insights?tab=recurring`). Pulled out into its own destination —
// pushed from Home the same way Budgets and Goals are — and built like
// Wallet / Insights: the brand header banner with its sliding tab bar
// ([PageTabHeader], here with a back button since it's pushed), over
// swipeable tab pages.
// ─────────────────────────────────────────────────────────────────────────────

class RecurringScreen extends ConsumerStatefulWidget {
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  int _tab = 0;

  static const _tabs = ['Upcoming', 'All'];

  @override
  void initState() {
    super.initState();
    // Accounts are normally already warm from StartupPrefetch by the time
    // this screen opens, but a user who lands here first (never having
    // visited Wallet) needs this fallback — ported as-is from the old
    // Reports screen's Recurring tab.
    Future.microtask(() {
      final accts = ref.read(accountsProvider);
      if (!accts.isLoading && accts.isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: BackTitleHeader.overlayStyle,
      child: Scaffold(
        backgroundColor: context.nc.headerScaffoldBg,
        body: CollapsingScrollHeader(
          // Same collapse distance as Wallet / Insights.
          collapseExtent: 240,
          expandedExtent: PageTabHeader.expandedHeight(context),
          collapsedExtent: PageTabHeader.collapsedHeight(context),
          resetSignal: _tab,
          headerBuilder: (context, t) => PageTabHeader(
            title: 'Recurring',
            tabs: _tabs,
            selectedIndex: _tab,
            t: t,
            onBack: () => NafiaAppBar.defaultBack(context),
            onChanged: (i) => setState(() => _tab = i),
          ),
          child: ColoredBox(
            color: context.nc.scaffold,
            child: SwipeableTabView(
              selectedIndex: _tab,
              onChanged: (i) => setState(() => _tab = i),
              children: [
                RecurringTab(
                  accountsState: accountsState,
                  view: RecurringView.upcoming,
                ),
                RecurringTab(
                  accountsState: accountsState,
                  view: RecurringView.all,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
