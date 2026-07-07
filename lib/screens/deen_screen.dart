import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../widgets/islamic_header_background.dart';
import '../widgets/sliding_tab_bar.dart';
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
  Color _fabTo   = _fabColorFor(AmanaSubTab.debtsOwed);

  static Color _fabColorFor(AmanaSubTab tab) {
    switch (tab) {
      case AmanaSubTab.debtsOwed:  return NafiaColors.negative;
      case AmanaSubTab.loansGiven: return NafiaColors.brand;
      case AmanaSubTab.pledges:    return NafiaColors.gold;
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
    _fabTo   = _fabColorFor(newTab);
    _fabColorCtrl.forward(from: 0);
    setState(() => _amanaSubTab = newTab);
  }

  AmanahType get _currentAmanahType {
    switch (_amanaSubTab) {
      case AmanaSubTab.debtsOwed:  return AmanahType.DEBT_OWED;
      case AmanaSubTab.loansGiven: return AmanahType.LOAN_GIVEN;
      case AmanaSubTab.pledges:    return AmanahType.PLEDGE;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: Stack(
        children: [
          Column(
            children: [
              _DeenHeader(
                selectedTab: _activeTab.index,
                onTabChanged: (i) => setState(() => _activeTab = _DeenTab.values[i]),
              ),
              Expanded(
                child: ColoredBox(
                  color: context.nc.scaffold,
                  child: _buildTabContent(context),
                ),
              ),
            ],
          ),
          if (_activeTab == _DeenTab.amana)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              right: 16,
              child: AnimatedBuilder(
                animation: _fabColorCurve,
                builder: (context, _) {
                  final color = Color.lerp(_fabFrom, _fabTo, _fabColorCurve.value)!;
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
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context) {
    switch (_activeTab) {
      case _DeenTab.amana:
        return AmanaTab(
          subTab: _amanaSubTab,
          onSubTabChanged: _onSubTabChanged,
        );
      case _DeenTab.sadaqah:
        return SadaqahTabContent(onNavigate: () => context.push('/insights/sadaqah'));
      case _DeenTab.zakat:
        return ZakatTabContent(onNavigate: () => context.push('/insights/zakat'));
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header (matches Insights / Wallet pattern)
// ─────────────────────────────────────────────────────────────────────────────

class _DeenHeader extends StatelessWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;

  const _DeenHeader({required this.selectedTab, required this.onTabChanged});

  static const _tabs = ['Amana', 'Sadaqah', 'Zakat'];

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
              Row(
                children: [
                  Text(
                    'Deen Tools',
                    style: GoogleFonts.fraunces(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'بِسْمِ اللهِ الرَّحْمَٰنِ الرَّحِيمِ',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFFAEC6E8),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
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
