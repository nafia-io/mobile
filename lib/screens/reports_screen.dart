import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/insights_query.dart';
import '../models/report_query.dart';
import '../providers/insights_filter_provider.dart';
import '../providers/reports_provider.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
import '../widgets/navigation/swipeable_tab_view.dart';
import '../widgets/reports/breakdown_tab.dart';
import '../widgets/reports/cash_flow_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Reports Screen  (Cash Flow + Spending + Income tabs)
//
// The `/insights` destination — folds in what used to be the separate
// Insights screen's Snapshots tab (now Cash Flow's monthly summary +
// history). Recurring used to be a 4th tab here but now lives at its own
// `/recurring` destination, pushed from Home like Budgets and Goals.
// ─────────────────────────────────────────────────────────────────────────────

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _tab = 1;

  static const _tabs = ['Income', 'Cash Flow', 'Spending'];

  @override
  Widget build(BuildContext context) {
    // The Reports screen's own query owns `tags`, but the tag *scope itself*
    // is shared app-wide state (the same pill Insights → Snapshots used) —
    // mirror any change made from elsewhere into this screen's query rather
    // than watching it directly, which would reset the rest of the query
    // (range/groupBy/chart) back to its defaults on every tag change.
    ref.listen<InsightsTagScope>(insightsTagScopeProvider, (_, next) {
      ref.read(reportQueryProvider.notifier).setTags(next);
    });

    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: CollapsingScrollHeader(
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
              const BreakdownTab(
                flow: ReportFlowType.income,
                emptyMessage: "Couldn't load income.",
              ),
              const CashFlowTab(),
              const BreakdownTab(
                flow: ReportFlowType.expense,
                emptyMessage: "Couldn't load spending.",
              ),
            ],
          ),
        ),
      ),
    );
  }
}
