import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../models/goal_preview.dart';
import '../../tap_scale_button.dart';

/// One slim bar under the header: filled to the current question, with "n of N" beside it. The
/// number of questions depends on the kind of goal, so it is a bar rather than a fixed row of
/// segments.
///
/// Given the flow's [pages] controller the fill follows the page's own position, so it moves with
/// the slide itself (and a jump lands it at once) rather than running a second animation beside it;
/// without one it eases to the new fraction.
class GoalProgressBar extends StatelessWidget {
  /// Zero-based index of the question being asked.
  final int index;
  final int total;
  final PageController? pages;
  const GoalProgressBar({super.key, required this.index, required this.total, this.pages});

  double _fraction(double position) => total <= 1 ? 1.0 : ((position + 1) / total).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    // heightFactor matters: a Stack hands its children loose constraints, and a ColoredBox with no
    // child shrinks to the smallest size it is allowed, which would draw the fill 0px tall.
    Widget fill(double fraction) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      heightFactor: 1,
      child: ColoredBox(color: nc.brandAccent),
    );
    final controller = pages;
    final Widget bar = controller == null
        ? TweenAnimationBuilder<double>(
            tween: Tween(end: _fraction(index.toDouble())),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => fill(v),
          )
        : AnimatedBuilder(
            animation: controller,
            builder: (_, _) {
              final live = controller.hasClients && controller.position.haveDimensions;
              return fill(_fraction(live ? (controller.page ?? index.toDouble()) : index.toDouble()));
            },
          );
    return Semantics(
      label: 'Question ${index + 1} of $total',
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: Stack(
                  children: [
                    Positioned.fill(child: ColoredBox(color: nc.border)),
                    bar,
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text('${index + 1} of $total', style: TextStyle(fontSize: 11, color: nc.textMuted)),
        ],
      ),
    );
  }
}

/// Concentric hairline rings behind a hero, the same motif as the app's header art, drawn quietly
/// so a badge sits in them rather than on them.
class CreateRings extends StatelessWidget {
  final double height;
  final Color color;
  final Widget child;
  const CreateRings({super.key, required this.height, required this.color, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _RingsPainter(color, height / 2),
      child: Center(child: child),
    ),
  );
}

class _RingsPainter extends CustomPainter {
  final Color color;
  final double maxRadius;
  _RingsPainter(this.color, this.maxRadius);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 1; i <= 3; i++) {
      final r = maxRadius * (0.45 + 0.27 * (i - 1));
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = color.withValues(alpha: 0.16 - 0.04 * (i - 1)),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color || old.maxRadius != maxRadius;
}

/// A rounded pill the user taps to choose one thing from a few ("1 year", "No deadline").
class ChoicePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const ChoicePill({super.key, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? nc.brandAccent : nc.surface,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected ? null : NafiaShadows.card,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : nc.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// A step's title (Fraunces) and, optionally, one line under it.
class CreateHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  const CreateHeading({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: NafiaNumberText.style(
            fontSize: 30,
            color: nc.textPrimary,
            height: 1.15,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: nc.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

/// The white card the flow's choices sit on, with no border; tinted in brand when [selected]. A
/// tappable one sinks under the finger ([TapScaleButton]).
class CreateCard extends StatelessWidget {
  final Widget child;
  final bool selected;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  const CreateCard({
    super.key,
    required this.child,
    this.selected = false,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: padding,
      decoration: BoxDecoration(
        color: selected ? nc.brandLight : nc.surface,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: NafiaShadows.card,
      ),
      child: child,
    );
    // The app's own press: it sinks a little under the finger, rather than a ripple.
    return onTap == null ? card : TapScaleButton(onTap: onTap, child: card);
  }
}

/// A round selection mark: a filled tick when [on], an empty ring when not.
class SelectMark extends StatelessWidget {
  final bool on;
  const SelectMark({super.key, required this.on});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? nc.brandAccent : Colors.transparent,
        border: on ? null : Border.all(color: nc.border, width: 1.5),
      ),
      child: on
          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
          : null,
    );
  }
}

/// How a goal reads against what the last months left over: the Figma "Verdict chip".
class VerdictChip extends StatelessWidget {
  final GoalVerdict verdict;
  const VerdictChip({super.key, required this.verdict});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final (label, bg, fg, icon) = switch (verdict) {
      GoalVerdict.onTrack => ('On track', nc.positiveSurface, nc.positive, Icons.check_rounded),
      GoalVerdict.stretch => ('Stretch', nc.warningSurface, nc.warning, Icons.priority_high_rounded),
      GoalVerdict.unaffordable => ('Not affordable yet', nc.negativeSurface, nc.negative, Icons.priority_high_rounded),
      GoalVerdict.noHistory => ('Not enough history', nc.muted, nc.textSecondary, Icons.schedule_rounded),
      GoalVerdict.noDate => ('No date set', nc.muted, nc.textSecondary, Icons.event_outlined),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 5, 12, 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }
}

/// A quiet note: an icon and a line or two on a tinted plate.
class CreateNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? tint;
  final Color? iconColor;

  const CreateNote({
    super.key,
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.tint,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tint ?? nc.goldLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: iconColor ?? NafiaColors.gold),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, height: 1.45, color: nc.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
