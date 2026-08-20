import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
import '../widgets/navigation/swipeable_tab_view.dart';
import '../models/amanah.dart';
import '../widgets/deen/deen_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Deen Screen
// ─────────────────────────────────────────────────────────────────────────────

enum _DeenTab { amana, sadaqah, zakat }

class DeenScreen extends StatefulWidget {
  const DeenScreen({super.key});

  @override
  State<DeenScreen> createState() => _DeenScreenState();
}

class _DeenScreenState extends State<DeenScreen>
    with SingleTickerProviderStateMixin {
  _DeenTab _activeTab = _DeenTab.amana;
  AmanaSubTab _amanaSubTab = AmanaSubTab.debtsOwed;

  late final AnimationController _fabColorCtrl;
  late final CurvedAnimation _fabColorCurve;
  Color _fabFrom = _fabColorFor(AmanaSubTab.debtsOwed);
  Color _fabTo = _fabColorFor(AmanaSubTab.debtsOwed);

  static Color _fabColorFor(AmanaSubTab tab) {
    switch (tab) {
      case AmanaSubTab.debtsOwed:
        return NafiaColors.negative;
      case AmanaSubTab.loansGiven:
        return NafiaColors.brand;
      case AmanaSubTab.pledges:
        return NafiaColors.gold;
    }
  }

  @override
  void initState() {
    super.initState();
    _fabColorCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _fabColorCurve = CurvedAnimation(
      parent: _fabColorCtrl,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _fabColorCtrl.dispose();
    super.dispose();
  }

  void _onSubTabChanged(AmanaSubTab newTab) {
    // Capture mid-animation color so rapid switches feel smooth
    final current = Color.lerp(_fabFrom, _fabTo, _fabColorCurve.value)!;
    _fabFrom = current;
    _fabTo = _fabColorFor(newTab);
    _fabColorCtrl.forward(from: 0);
    setState(() => _amanaSubTab = newTab);
  }

  AmanahType get _currentAmanahType {
    switch (_amanaSubTab) {
      case AmanaSubTab.debtsOwed:
        return AmanahType.DEBT_OWED;
      case AmanaSubTab.loansGiven:
        return AmanahType.LOAN_GIVEN;
      case AmanaSubTab.pledges:
        return AmanahType.PLEDGE;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: Stack(
        children: [
          CollapsingScrollHeader(
            collapseExtent: 90,
            expandedExtent: PageTabHeader.expandedHeight(context),
            collapsedExtent: PageTabHeader.collapsedHeight(context),
            resetSignal: _activeTab,
            headerBuilder: (context, t) => PageTabHeader(
              title: 'Deen',
              tabs: const ['Amana', 'Sadaqah', 'Zakat'],
              selectedIndex: _activeTab.index,
              t: t,
              onChanged: (i) => setState(() => _activeTab = _DeenTab.values[i]),
            ),
            child: ColoredBox(
              color: context.nc.scaffold,
              child: SwipeableTabView(
                selectedIndex: _activeTab.index,
                onChanged: (i) =>
                    setState(() => _activeTab = _DeenTab.values[i]),
                children: [
                  AmanaTab(
                    subTab: _amanaSubTab,
                    onSubTabChanged: _onSubTabChanged,
                  ),
                  const SadaqahTabContent(),
                  ZakatTabContent(
                    onNavigate: () => context.push('/insights/zakat'),
                  ),
                ],
              ),
            ),
          ),
          if (_activeTab == _DeenTab.amana)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              right: 16,
              child: AnimatedBuilder(
                animation: _fabColorCurve,
                builder: (context, _) {
                  final color = Color.lerp(
                    _fabFrom,
                    _fabTo,
                    _fabColorCurve.value,
                  )!;
                  return GestureDetector(
                    onTap: () => showAmanahRecordSheet(
                      context,
                      type: _currentAmanahType,
                    ),
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_activeTab == _DeenTab.sadaqah)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              right: 16,
              child: GestureDetector(
                onTap: () => showSadaqahMenuSheet(context),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: NafiaColors.brand,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: NafiaColors.brand.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.volunteer_activism_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
