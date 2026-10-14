import 'package:flutter/material.dart';
import '../providers/subscription_provider.dart';
import '../services/subscription_ended_prompt.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
import '../widgets/navigation/scaffold_with_nav_bar.dart';
import '../widgets/navigation/swipeable_tab_view.dart';
import '../models/amanah.dart';
import '../providers/deen_tab_request_provider.dart';
import '../widgets/deen/deen_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Deen Screen
// ─────────────────────────────────────────────────────────────────────────────
//
// One flat PageView underlies everything. Its pages are
//   0: Amana / Debts Owed   1: Amana / Loans Given   2: Sadaqah   3: Zakat
// so an overscroll past Loans Given flows straight on into Sadaqah with the
// pager's own physics — no nesting, no hand-off hacks. The header's three tabs
// (Amana / Sadaqah / Zakat) index by "section": pages 0–1 are both Amana.
//
// The "About Amana" banner + Debts/Loans segmented control render once
// ([AmanaChrome]), pinned above the pager, and collapse/fade out as the live
// page offset crosses from Loans (1) toward Sadaqah (2).

class DeenScreen extends ConsumerStatefulWidget {
  const DeenScreen({super.key});

  @override
  ConsumerState<DeenScreen> createState() => _DeenScreenState();
}

class _DeenScreenState extends ConsumerState<DeenScreen>
    with SingleTickerProviderStateMixin {
  static const int _kAmanaPages = 2; // pages [0, 1] are Amana sub-tabs
  static const int _kInitialPage = 2; // Sadaqah

  late final PageController _pageController;

  /// The page the pager has settled on (drives the header, the FAB, and the
  /// collapsing header's reset). Distinct from the live fractional offset the
  /// chrome fades against.
  int _settledPage = _kInitialPage;

  /// Which Amana sub-page to return to when "Amana" is tapped from elsewhere.
  int _lastAmanaSub = 0;

  late final AnimationController _fabColorCtrl;
  late final CurvedAnimation _fabColorCurve;
  late Color _fabFrom;
  late Color _fabTo;
  bool _fabColorInitialized = false;

  int get _headerIndex =>
      _settledPage < _kAmanaPages ? 0 : _settledPage - (_kAmanaPages - 1);

  AmanaSubTab get _settledSubTab =>
      _settledPage == 1 ? AmanaSubTab.loansGiven : AmanaSubTab.debtsOwed;

  AmanahType get _currentAmanahType => amanahTypeFor(_settledSubTab);

  Color _fabColorFor(AmanaSubTab tab) =>
      tab == AmanaSubTab.loansGiven ? context.nc.positive : context.nc.negative;

  @override
  void initState() {
    super.initState();
    // Someone sent here for a section (e.g. "Record amanah" from Wallet) lands
    // on it; anyone else on Sadaqah, as before.
    final requested = ref.read(deenTabRequestProvider);
    if (requested != null) {
      _settledPage = _pageForHeader(requested.index);
      if (_settledPage < _kAmanaPages) _lastAmanaSub = _settledPage;
      // Not inside initState: a provider can't be written while the tree builds.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(deenTabRequestProvider.notifier).clear();
      });
    }
    // Already mounted (the branch is kept alive): the request arrives later.
    ref.listenManual<DeenSection?>(deenTabRequestProvider, (_, next) {
      if (next == null) return;
      ref.read(deenTabRequestProvider.notifier).clear();
      _goToPage(_pageForHeader(next.index));
    });
    _pageController = PageController(initialPage: _settledPage);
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    // _fabColorFor reads context.nc (Theme.of), which isn't available yet in
    // initState — the widget isn't attached to the tree. Seed the color here
    // instead, once, so a later theme change doesn't clobber an in-flight
    // fade started by _onPageSettled.
    if (!_fabColorInitialized) {
      _fabColorInitialized = true;
      _fabFrom = _fabColorFor(_settledSubTab);
      _fabTo = _fabFrom;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _fabColorCtrl.dispose();
    super.dispose();
  }

  void _onPageSettled(int page) {
    if (page == _settledPage) return;
    final prevSub = _settledPage < _kAmanaPages ? _settledSubTab : null;
    setState(() {
      _settledPage = page;
      if (page < _kAmanaPages) _lastAmanaSub = page;
    });
    final nextSub = page < _kAmanaPages
        ? (page == 1 ? AmanaSubTab.loansGiven : AmanaSubTab.debtsOwed)
        : null;
    if (nextSub != null && nextSub != prevSub) {
      // Capture the mid-animation colour so rapid switches stay smooth.
      final current = Color.lerp(_fabFrom, _fabTo, _fabColorCurve.value)!;
      _fabFrom = current;
      _fabTo = _fabColorFor(nextSub);
      _fabColorCtrl.forward(from: 0);
    }
  }

  void _goToPage(int target) {
    if (!_pageController.hasClients) {
      _onPageSettled(target);
      return;
    }
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  /// The pager page a header tab shows: "Amana" returns to the sub-page last
  /// used there, the rest sit after the two Amana pages.
  int _pageForHeader(int headerIndex) =>
      headerIndex == 0 ? _lastAmanaSub : headerIndex + (_kAmanaPages - 1);

  void _onHeaderTabTapped(int headerIndex) {
    _goToPage(_pageForHeader(headerIndex));
  }

  /// Live page position (fractional while dragging); falls back to the initial
  /// page before the controller is attached / laid out.
  double get _livePage {
    if (!_pageController.hasClients) return _settledPage.toDouble();
    return _pageController.page ?? _settledPage.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: Stack(
        children: [
          CollapsingScrollHeader(
            // See reports_screen.dart's identical constant for why this
            // isn't 90 any more — a short collapse distance made the header
            // snap collapsed almost instantly instead of easing with the
            // scroll.
            collapseExtent: 240,
            expandedExtent: PageTabHeader.expandedHeight(context),
            collapsedExtent: PageTabHeader.collapsedHeight(context),
            // Reset only on a real section change (Amana/Sadaqah/Zakat). A
            // Debts↔Loans move keeps _headerIndex == 0, so the collapse stays.
            resetSignal: _headerIndex,
            headerBuilder: (context, t) => PageTabHeader(
              title: 'Deen',
              tabs: const ['Amana', 'Sadaqah', 'Zakat'],
              selectedIndex: _headerIndex,
              t: t,
              onChanged: _onHeaderTabTapped,
            ),
            child: ColoredBox(
              color: context.nc.scaffold,
              child: Column(
                children: [
                  // Chrome for the Amana pages: full height while the live page
                  // is at/left of Loans (1), then collapses + fades in lock-step
                  // with the swipe toward Sadaqah (2).
                  AnimatedBuilder(
                    animation: _pageController,
                    builder: (context, _) {
                      final amananess = (_kAmanaPages - _livePage).clamp(
                        0.0,
                        1.0,
                      );
                      if (amananess == 0) return const SizedBox.shrink();
                      final subIndex = _livePage.round().clamp(
                        0,
                        _kAmanaPages - 1,
                      );
                      return ClipRect(
                        child: Align(
                          alignment: Alignment.topCenter,
                          heightFactor: amananess,
                          child: Opacity(
                            opacity: amananess,
                            child: AmanaChrome(
                              subTab: subIndex == 1
                                  ? AmanaSubTab.loansGiven
                                  : AmanaSubTab.debtsOwed,
                              onSubTabChanged: (t) => _goToPage(t.index),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Expanded(
                    child: SwipeableTabView(
                      controller: _pageController,
                      selectedIndex: _settledPage,
                      onChanged: _onPageSettled,
                      children: [
                        const AmanaSubTabBody(subTab: AmanaSubTab.debtsOwed),
                        const AmanaSubTabBody(subTab: AmanaSubTab.loansGiven),
                        const SadaqahTabContent(),
                        ZakatTabContent(
                          onNavigate: () => context.push('/insights/zakat'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_headerIndex == 0)
            Positioned(
              // Deen is a shell branch under the floating pill; this FAB
              // floats beside it at the same height — see
              // wallet_screen.dart's identical fix.
              bottom: context.navBarSideFabBottom,
              right: 16,
              child: AnimatedBuilder(
                animation: _fabColorCurve,
                builder: (context, _) {
                  final color = Color.lerp(
                    _fabFrom,
                    _fabTo,
                    _fabColorCurve.value,
                  )!;
                  return Consumer(
                    builder: (context, ref, child) => GestureDetector(
                      onTap: ref.watch(isReadOnlyProvider)
                          ? () => SubscriptionEndedPrompt.open(context)
                          : () => showAmanahRecordSheet(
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
                    ),
                  );
                },
              ),
            ),
          if (_headerIndex == 1)
            Positioned(
              bottom: context.navBarSideFabBottom,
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
