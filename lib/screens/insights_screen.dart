import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';
import '../widgets/islamic_header_background.dart';
import '../widgets/sliding_tab_bar.dart';
import '../widgets/insights/snapshots_tab.dart';
import '../widgets/insights/recurring_tab.dart';
import '../widgets/insights/budget_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Insights Screen  (Snapshots + Recurring + Budget tabs)
// ─────────────────────────────────────────────────────────────────────────────

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: Column(
        children: [
          _InsightsHeader(
            selectedTab: _tab,
            onTabChanged: (i) => setState(() => _tab = i),
          ),
          Expanded(
            child: ColoredBox(
              color: context.nc.scaffold,
              child: IndexedStack(
                index: _tab,
                children: const [
                  SnapshotsTab(),
                  RecurringTab(),
                  BudgetTab(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────────────

class _InsightsHeader extends StatelessWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;

  const _InsightsHeader({
    required this.selectedTab,
    required this.onTabChanged,
  });

  static const _tabs = ['Snapshots', 'Recurring', 'Budget'];

  @override
  Widget build(BuildContext context) {
    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Insights',
                style: GoogleFonts.fraunces(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              SlidingTabBar(
                tabs: _tabs,
                selectedIndex: selectedTab,
                onChanged: onTabChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
