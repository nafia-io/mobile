import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../providers/branch_transition_provider.dart';

/// Height of the floating nav pill itself (the rounded capsule), excluding
/// the transparent margin around it and the bottom safe-area inset.
const double kNafiaNavPillHeight = 60.0;

/// Transparent gap above the pill, inside the space the nav bar reserves.
/// The pill "hovers" in this padding over the scrolling content.
const double kNafiaNavPillVMargin = 12.0;

/// Transparent gap below the pill, between it and the bottom safe-area
/// inset (which [SafeArea] adds on top of this). Zero — that inset alone
/// already clears the home indicator on notched devices, so any further
/// margin here just stacks on top of it and reads as the pill floating
/// well above the bottom edge rather than resting near it.
const double kNafiaNavPillVMarginBottom = 0.0;

/// Total vertical space the nav bar reserves, excluding the bottom
/// safe-area inset (which [SafeArea] adds on top). Kept under this name so
/// [navBarClearance] and every screen that pads its scroll content by
/// `MediaQuery.paddingOf(context).bottom + n` keep clearing the bar.
const double kNafiaNavBarHeight =
    kNafiaNavPillHeight + kNafiaNavPillVMargin + kNafiaNavPillVMarginBottom;

/// Horizontal inset of the pill from the screen edges — this is what makes
/// it read as a narrower, floating bar rather than a full-width dock.
const double kNafiaNavPillHMargin = 20.0;

/// Diameter of the circular floating buttons (Wallet's link-account FAB,
/// Deen's Amanah/Sadaqah FABs) meant to float *beside* the nav pill at
/// roughly the same height, not stacked above it clear of the bar.
const double kNafiaSideFabDiameter = 56.0;

/// [ScaffoldWithNavBar] sets `extendBody: true` so screen content can
/// visually scroll behind the floating nav bar. That also means every
/// branch screen's viewport reports the *full* device height, including
/// the space the nav bar reserves. Any content that must be fully visible
/// above the nav bar — most commonly a centered empty state — needs to
/// exclude [navBarClearance] before centering, or it will appear centered
/// in space that's partly behind the bar.
extension NafiaNavBarClearance on BuildContext {
  /// Flutter's own `extendBody: true` contract already rewrites the body's
  /// `MediaQuery.padding.bottom` to the *rendered* height of
  /// `bottomNavigationBar` — device safe-area inset, pill margins and pill
  /// height, all folded in by the framework before this context ever sees
  /// it (confirmed directly against a real `extendBody` Scaffold, not
  /// assumed). Adding [kNafiaNavBarHeight] on top of it, as this used to,
  /// double-counted the pill and made every empty state under this shell
  /// (Home/Wallet/Insights/Deen) center itself a whole pill-height too high.
  double get navBarClearance => MediaQuery.paddingOf(this).bottom;

  /// Bottom offset for a [kNafiaSideFabDiameter] circular button that
  /// should float beside the pill, just above it with a small gap, rather
  /// than clear above it with a large one — the shape Wallet/Deen's FABs
  /// were designed against before the pill's own margins changed under
  /// them.
  ///
  /// Deliberately *not* derived from the corrected [navBarClearance] the
  /// way you'd expect from the doc comment above: doing that literally
  /// centers the FAB on the pill's own vertical span, but the FAB sits at
  /// `right: 16` while the pill's own margin is [kNafiaNavPillHMargin] (20)
  /// — so a FAB truly centered on the pill overlaps its footprint by ~52pt
  /// and renders behind the pill's frosted glass, since `bottomNavigationBar`
  /// composites on top of `body` under `extendBody`. This keeps reading
  /// the pre-fix (already-inflated) [MediaQuery.paddingOf] value directly,
  /// which is what actually produces the small clear-above gap in
  /// production today — a real, working visual, not a bug to derive away.
  double get navBarSideFabBottom =>
      MediaQuery.paddingOf(this).bottom +
      kNafiaNavPillVMarginBottom +
      (kNafiaNavPillHeight - kNafiaSideFabDiameter) / 2;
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
    final nc = context.nc;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(kNafiaNavPillHeight / 2);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          kNafiaNavPillHMargin,
          kNafiaNavPillVMargin,
          kNafiaNavPillHMargin,
          kNafiaNavPillVMarginBottom,
        ),
        child: RepaintBoundary(
          // Shadow sits on the outer box (outside the clip); the frosted
          // fill + blur are clipped to the same radius inside it.
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: const Color(
                    0xFF0F172A,
                  ).withValues(alpha: isDark ? 0.36 : 0.14),
                  blurRadius: 30,
                  spreadRadius: -6,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: const Color(
                    0xFF0F172A,
                  ).withValues(alpha: isDark ? 0.24 : 0.05),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: SizedBox(
                height: kNafiaNavPillHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    BackdropFilter(
                      // Android's Impeller backend renders a clipped
                      // BackdropFilter's blur noticeably softer than iOS's
                      // Metal path for the same sigma — pushed well past
                      // what iOS alone would need so the pill still reads
                      // as glass rather than a flat tint on Android.
                      filter: ImageFilter.blur(sigmaX: 34, sigmaY: 34),
                      child: Container(
                        // Translucent, not near-opaque, so the blurred
                        // content actually shows through — a fill this
                        // light is what makes the blur legible as glass
                        // instead of being masked by solid paint.
                        color: nc.navBg.withValues(alpha: isDark ? 0.38 : 0.30),
                      ),
                    ),
                    // Glass sheen: a soft top-down light gradient, the
                    // classic frosted-glass highlight. Sells "glass" on
                    // its own even where the backdrop blur underneath is
                    // weak, which is exactly the Android case above.
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.55],
                            colors: [
                              Colors.white.withValues(
                                alpha: isDark ? 0.08 : 0.22,
                              ),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(_items.length, (i) {
                        return Expanded(
                          child: _NavPill(
                            item: _items[i],
                            selected: currentIndex == i,
                            onTap: () => onTap(i),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A single nav destination: icon over label, always labelled. Selection
/// is expressed with colour, a filled icon and a gentle lift — no sliding
/// capsule.
class _NavPill extends StatelessWidget {
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavPill({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final activeColor = nc.brandAccent;
    final idleColor = nc.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: _duration,
              curve: Curves.easeOutBack,
              child: AnimatedSwitcher(
                duration: _duration,
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  key: ValueKey(selected),
                  color: selected ? activeColor : idleColor,
                  size: 23,
                ),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: _duration,
              curve: Curves.easeOut,
              style: TextStyle(
                fontSize: 10.5,
                height: 1,
                letterSpacing: 0.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeColor : idleColor,
              ),
              child: Text(
                item.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
