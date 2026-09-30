import 'package:flutter/material.dart';

import '../config/theme.dart';

/// Pulses the opacity of [child] on the app's skeleton rhythm (900 ms, ease in/out) —
/// the animation behind every skeleton, for a placeholder whose shape isn't a plain
/// rounded box (a ring, an arc). Two of these mounted in the same frame stay in step, so a
/// composite skeleton pulses as one.
class SkeletonOpacityPulse extends StatefulWidget {
  const SkeletonOpacityPulse({
    super.key,
    required this.child,
    this.minOpacity = 0.35,
    this.maxOpacity = 0.75,
  });

  final Widget child;
  final double minOpacity;
  final double maxOpacity;

  @override
  State<SkeletonOpacityPulse> createState() => _SkeletonOpacityPulseState();
}

class _SkeletonOpacityPulseState extends State<SkeletonOpacityPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _rebuildTween();
  }

  void _rebuildTween() {
    _opacity = Tween<double>(
      begin: widget.minOpacity,
      end: widget.maxOpacity,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void didUpdateWidget(SkeletonOpacityPulse old) {
    super.didUpdateWidget(old);
    if (old.minOpacity != widget.minOpacity ||
        old.maxOpacity != widget.maxOpacity) {
      _rebuildTween();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, child) => Opacity(opacity: _opacity.value, child: child),
        child: widget.child,
      ),
    );
  }
}

/// The animated pulse itself — fills whatever box it is given. Colour defaults to
/// [NafiaThemeExt.borderLight]; pass `Colors.white` (or another light colour) when the
/// skeleton sits on a dark/branded surface.
class SkeletonPulse extends StatelessWidget {
  const SkeletonPulse({
    super.key,
    this.borderRadius = 8,
    this.color,
    this.minOpacity = 0.35,
    this.maxOpacity = 0.75,
  });

  final double borderRadius;
  final Color? color;
  final double minOpacity;
  final double maxOpacity;

  @override
  Widget build(BuildContext context) {
    return SkeletonOpacityPulse(
      minOpacity: minOpacity,
      maxOpacity: maxOpacity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? context.nc.borderLight,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

/// A pulsing placeholder that occupies the **exact line box** of the text it stands in
/// for, so swapping it for the real [Text] shifts nothing — no jump in height, no jump
/// in baseline.
///
/// It works by laying out an invisible [sample] string in the real [style]: that
/// reserves the true width and height (line-height multiplier, ascent/descent and all),
/// and the visible bar sits inside that box at [widthFactor] × [heightFactor],
/// positioned by [align].
///
/// ```dart
/// isLoading
///   ? SkeletonText(style: _amountStyle, sample: r'$00,000.00', color: Colors.white)
///   : Text(formatted, style: _amountStyle)
/// ```
///
/// Prefer this over a hand-sized `Container(width: …, height: …)` for any skeleton that
/// stands directly in for a piece of text — a hardcoded box is never quite the text's
/// size and the mismatch reads as a flicker every time the value loads.
class SkeletonText extends StatelessWidget {
  const SkeletonText({
    super.key,
    required this.style,
    required this.sample,
    this.widthFactor = 0.8,
    this.heightFactor = 0.58,
    this.borderRadius = 6,
    this.color,
    this.align = Alignment.centerLeft,
    this.maxLines = 1,
    this.minOpacity = 0.35,
    this.maxOpacity = 0.75,
  });

  /// The exact [TextStyle] the real text will use — this is what makes the box correct.
  final TextStyle style;

  /// A string whose laid-out size the placeholder borrows. Use something the same
  /// *shape* as the real value (`r'$00,000.00'` for a currency amount, `'Category name'`
  /// for a label) — its width is the placeholder's width before [widthFactor].
  final String sample;

  final double widthFactor;
  final double heightFactor;
  final double borderRadius;

  /// Pulse colour. Defaults to [NafiaThemeExt.borderLight]; pass `Colors.white` on a
  /// dark or branded surface.
  final Color? color;

  final AlignmentGeometry align;
  final int maxLines;

  /// Pulse opacity range — the light default suits a `borderLight` bar; pass a gentler
  /// range (e.g. 0.25 / 0.55) for a white bar on a dark or branded surface.
  final double minOpacity;
  final double maxOpacity;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Invisible sizer — reserves the real text's box.
        Opacity(
          opacity: 0,
          child: Text(
            sample,
            style: style,
            maxLines: maxLines,
            softWrap: false,
          ),
        ),
        Positioned.fill(
          child: Align(
            alignment: align,
            child: FractionallySizedBox(
              widthFactor: widthFactor.clamp(0.0, 1.0),
              heightFactor: heightFactor.clamp(0.0, 1.0),
              child: SkeletonPulse(
                borderRadius: borderRadius,
                color: color,
                minOpacity: minOpacity,
                maxOpacity: maxOpacity,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Multi-line variant — [lines] bars at the [style]'s line height, the last one
/// shortened to [lastLineFactor]. For a paragraph placeholder (a description, a body of
/// help text) rather than a single value.
class SkeletonParagraph extends StatelessWidget {
  const SkeletonParagraph({
    super.key,
    required this.style,
    this.lines = 3,
    this.lastLineFactor = 0.55,
    this.spacing = 6,
    this.borderRadius = 6,
    this.heightFactor = 0.62,
    this.color,
  });

  final TextStyle style;
  final int lines;
  final double lastLineFactor;
  final double spacing;
  final double borderRadius;
  final double heightFactor;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // One line of [style], measured exactly — so the paragraph reserves the same
    // vertical space the real text will take.
    final tp = TextPainter(
      text: TextSpan(text: '\u200b', style: style),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final lineHeight = tp.height;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines; i++) ...[
          if (i > 0) SizedBox(height: spacing),
          SizedBox(
            height: lineHeight,
            width: double.infinity,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (i == lines - 1 ? lastLineFactor : 1.0).clamp(
                  0.0,
                  1.0,
                ),
                heightFactor: heightFactor.clamp(0.0, 1.0),
                child: SkeletonPulse(borderRadius: borderRadius, color: color),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
