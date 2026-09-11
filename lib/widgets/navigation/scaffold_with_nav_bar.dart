import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../providers/branch_transition_provider.dart';

/// Fixed height of [_NafiaNavBar]'s content row (excludes the bottom
/// safe-area inset, which is added on top by the [SafeArea] inside it).
const double kNafiaNavBarHeight = 60.0;

/// [ScaffoldWithNavBar] sets `extendBody: true` so screen content can
/// visually scroll behind the translucent-feeling nav bar. That also means
/// every branch screen's viewport reports the *full* device height,
/// including the space the nav bar physically occupies. Any content that
/// must be fully visible above the nav bar — most commonly a centered
/// empty state — needs to exclude [navBarClearance] before centering, or
/// it will appear centered in space that's partly hidden behind the bar.
extension NafiaNavBarClearance on BuildContext {
  double get navBarClearance =>
      kNafiaNavBarHeight + MediaQuery.paddingOf(this).bottom;
}

/// Drop-in replacement for `SliverFillRemaining(hasScrollBody: false,
/// child: Center(child: ...))` for any CustomScrollView living inside a
/// branch screen of [ScaffoldWithNavBar] (Wallet, Deen, etc.). Centers
/// [child] in the space actually visible above the bottom nav bar instead
/// of the full extendBody viewport.
class NavAwareEmptyState extends StatelessWidget {
  final Widget child;
  const NavAwareEmptyState({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: context.navBarClearance),
        child: Center(child: child),
      ),
    );
  }
}

class ScaffoldWithNavBar extends ConsumerWidget {
  const ScaffoldWithNavBar({required this.navigationShell, Key? key})
    : super(key: key ?? const ValueKey<String>('ScaffoldWithNavBar'));

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Every remaining branch (Home, Wallet, Insights, Deen) pins a dark blue/
    // navy header directly behind the status bar (IslamicHeaderBackground /
    // NafiaColors.headerScaffoldBg — both NafiaGradients.brand/brandDark),
    // regardless of the app's light/dark theme, so status bar icons are
    // always light here. Profile moved out of the shell (see the Home
    // header's profile icon), so there's no branch left with a light
    // scaffold background to special-case.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        // Explicit so a dropped frame during the branch slide transition (a
        // cold tab's first build) shows cream, not the white Android window
        // background behind it.
        backgroundColor: context.nc.scaffold,
        extendBody: true,
        body: navigationShell,
        bottomNavigationBar: _NafiaNavBar(
          currentIndex: navigationShell.currentIndex,
          onTap: (index) => _onTap(ref, index),
        ),
      ),
    );
  }

  void _onTap(WidgetRef ref, int index) {
    // Block a tap that lands mid-slide — see branch_transition_provider.dart.
    if (ref.read(branchTransitionInProgressProvider)) return;
    if (index != navigationShell.currentIndex) {
      // A tick on an actual tab change, not on re-tapping the current one
      // (which pops that branch to its root rather than "switching").
      // mediumImpact — selectionClick read as too faint to notice.
      HapticFeedback.mediumImpact();
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

class _NafiaNavBar extends StatelessWidget {
  final int currentIndex;
  final void Function(int) onTap;

  const _NafiaNavBar({required this.currentIndex, required this.onTap});

  static const _items = [
    _NavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    _NavItem(
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
      label: 'Wallet',
    ),
    _NavItem(
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart_rounded,
      label: 'Insights',
    ),
    _NavItem(
      icon: Icons.nights_stay_outlined,
      activeIcon: Icons.nights_stay_rounded,
      label: 'Deen',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.nc.navBg,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: kNafiaNavBarHeight,
          child: Row(
            children: List.generate(_items.length, (i) {
              final isSelected = currentIndex == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => onTap(i),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          child: Icon(
                            isSelected ? _items[i].activeIcon : _items[i].icon,
                            key: ValueKey(isSelected),
                            color: isSelected
                                ? context.nc.brandAccent
                                : context.nc.textSecondary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 3),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 180),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: isSelected
                                ? context.nc.brandAccent
                                : context.nc.textSecondary,
                          ),
                          child: Text(_items[i].label),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
