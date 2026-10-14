part of '../delete_account_screen.dart';

// ── Chrome ─────────────────────────────────────────────────────────────────

/// Close on the first page, back on the second, and where they are in two.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.page,
    required this.onClose,
    required this.onBack,
  });

  final _Page page;
  final VoidCallback? onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final first = page == _Page.beforeYouGo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          // A solid disc with a rim, not a faint wash: the sky art puts stars
          // (and the crescent's glow) under this corner, and a 12%-white circle
          // let one swallow the ✕.
          IconButton(
            tooltip: first ? 'Close' : 'Back',
            onPressed: first ? onClose : onBack,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF0A1128).withValues(alpha: 0.82),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
              minimumSize: const Size(44, 44),
            ),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                first ? Icons.close_rounded : Icons.arrow_back_rounded,
                key: ValueKey(first),
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          const Spacer(),
          Semantics(
            label: 'Step ${first ? 1 : 2} of 2',
            child: Row(
              children: [
                for (final p in _Page.values) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    width: p == page ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: p == page
                          ? OnboardingText.goldOnBlue
                          : Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  if (p != _Page.values.last) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const Spacer(),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// The two pages move like pages: the reasons come in from the right as
/// "before you go" leaves to the left, and back reverses it.
class _PageSwitcher extends StatelessWidget {
  const _PageSwitcher({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) =>
          Stack(children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final fromRight = child.key == const ValueKey(_Page.why);
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: const Interval(0.2, 1),
          ),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(fromRight ? 0.25 : -0.25, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// White-on-night body copy, for the lines the onboarding styles don't cover.
TextStyle _soft(double size, {double alpha = 0.82, FontWeight? weight}) =>
    TextStyle(
      fontSize: size,
      height: 1.4,
      fontWeight: weight ?? FontWeight.w400,
      color: Colors.white.withValues(alpha: alpha),
    );

/// A frosted panel on the night — the flow's card.
BoxDecoration _glass({Color? tint, double radius = 20}) => BoxDecoration(
  color: (tint ?? Colors.white).withValues(alpha: tint == null ? 0.08 : 0.14),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(
    color: (tint ?? Colors.white).withValues(alpha: tint == null ? 0.18 : 0.45),
  ),
);

/// A scroll area fades out above the actions instead of ending on a hard edge.
const _fadeAtBottom = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  stops: [0, 0.9, 1],
  colors: [Colors.white, Colors.white, Colors.transparent],
);

/// Soft red that holds on the night (the theme's negative is for cream).
const _kDangerOnNight = Color(0xFFFCA5A5);
