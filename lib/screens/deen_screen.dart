import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/islamic_header_background.dart';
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

class _DeenScreenState extends State<DeenScreen> {
  _DeenTab _activeTab = _DeenTab.amana;
  AmanaSubTab _amanaSubTab = AmanaSubTab.debtsOwed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIslamicHeaderScaffoldBg,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────────────────────
          IslamicHeaderBackground(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'بِسْمِ اللهِ الرَّحْمَٰنِ الرَّحِيمِ',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFAEC6E8),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Deen Tools',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Top tab pills
                    TabPills(
                      tabs: const ['Amana', 'Sadaqah', 'Zakat'],
                      selectedIndex: _activeTab.index,
                      onTap: (i) => setState(() => _activeTab = _DeenTab.values[i]),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // ── Content ─────────────────────────────────────────────────────────
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF4F5FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: _buildTabContent(context),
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
          onSubTabChanged: (t) => setState(() => _amanaSubTab = t),
        );
      case _DeenTab.sadaqah:
        return SadaqahTabContent(onNavigate: () => context.push('/insights/sadaqah'));
      case _DeenTab.zakat:
        return ZakatTabContent(onNavigate: () => context.push('/insights/zakat'));
    }
  }
}
