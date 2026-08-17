import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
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
  void didUpdateWidget(covariant InsightsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      setState(() => _tab = widget.initialTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: CollapsingScrollHeader(
        collapseExtent: 90,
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
          child: IndexedStack(
            index: _tab,
            children: const [SnapshotsTab(), RecurringTab()],
          ),
        ),
      ),
    );
  }
}
