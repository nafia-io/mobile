import 'package:flutter/material.dart';
import '../../config/theme.dart';

import '../glass_card.dart';

// ── Frequency toggle (One-time / Recurring) ───────────────────────────────────
// Sliding-pill segmented control, matching the same mechanic as the app's tab
// switchers (see `_SubTabBar` in deen_widgets.dart): an AnimatedPositioned
// background pill slides between segments instead of each segment drawing
// its own border/fill when selected.
class FrequencyToggle extends StatelessWidget {
  final bool isRecurring;
  final ValueChanged<bool> onChanged;

  const FrequencyToggle({
    super.key,
    required this.isRecurring,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SlidingSegmentedControl(
      labels: const ['One-time', 'Recurring'],
      icons: const [Icons.bolt_rounded, Icons.autorenew_rounded],
      selectedIndex: isRecurring ? 1 : 0,
      onChanged: (i) => onChanged(i == 1),
    );
  }
}

/// Generic sliding-pill segmented control: an AnimatedPositioned background
/// pill slides between segments instead of each segment drawing its own
/// border/fill when selected — the same mechanic the app's tab switchers use
/// (see `_SubTabBar` in deen_widgets.dart), reused here for any mutually
/// exclusive choice (frequency, weekly/monthly, day-of-week, etc).
class SlidingSegmentedControl extends StatelessWidget {
  final List<String> labels;
  final List<IconData>? icons;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final double fontSize;

  const SlidingSegmentedControl({
    super.key,
    required this.labels,
    this.icons,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 56,
    this.fontSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.nc.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                left: selectedIndex * segmentWidth,
                top: 0,
                width: segmentWidth,
                height: constraints.maxHeight,
                child: DecoratedBox(
                  decoration: glassSurfaceDecoration(context, radius: 11),
                ),
              ),
              Row(
                children: List.generate(labels.length, (i) {
                  final selected = i == selectedIndex;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: SizedBox(
                        height: constraints.maxHeight,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (icons != null) ...[
                              Icon(
                                icons![i],
                                size: 16,
                                color: selected
                                    ? NafiaColors.brand
                                    : context.nc.textSecondary,
                              ),
                              const SizedBox(width: 6),
                            ],
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: TextStyle(
                                fontSize: fontSize,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? NafiaColors.brand
                                    : context.nc.textSecondary,
                              ),
                              child: Text(labels[i]),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Context pill ───────────────────────────────────────────────────────────────
class ContextPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const ContextPill({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: NafiaColors.brand),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: NafiaColors.brand,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 6),
            const Icon(Icons.edit_rounded, size: 12, color: NafiaColors.brand),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: context.nc.brandLight,
        borderRadius: BorderRadius.circular(8),
      ),
      child: onTap == null
          ? child
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: child,
              ),
            ),
    );
  }
}

// ── Wizard step indicator ────────────────────────────────────────────────────
// Shared by the donation ("Make a donation") and round-up setup wizards —
// numbered circle steps with animated connector lines, driven by a caller-
// supplied label list so each wizard can have its own phase names.

const _kWizardCircleSlot =
    30.0; // fixed slot the circle animates within, so its center never shifts
const _kWizardLineHeight = 2.0;

class WizardStepIndicator extends StatelessWidget {
  final List<String> labels;
  final int currentPhase;
  final ValueChanged<int> onTapPhase;

  const WizardStepIndicator({
    super.key,
    required this.labels,
    required this.currentPhase,
    required this.onTapPhase,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      // Top-aligned so every item (circle column or connector line) can position
      // its own focal point at the same fixed y-offset from the row's top,
      // independent of the row's overall height (driven by the label text).
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(labels.length * 2 - 1, (i) {
        if (i.isOdd) {
          final filled = (i ~/ 2) < currentPhase;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.only(
                top: _kWizardCircleSlot / 2 - _kWizardLineHeight / 2,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _WizardAnimatedProgressLine(filled: filled),
              ),
            ),
          );
        }
        final step = i ~/ 2;
        final isDone = step < currentPhase;
        final isCurrent = step == currentPhase;
        final isReachable = step <= currentPhase;
        return GestureDetector(
          onTap: isReachable ? () => onTapPhase(step) : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: _kWizardCircleSlot,
                height: _kWizardCircleSlot,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    width: isCurrent ? _kWizardCircleSlot : 26,
                    height: isCurrent ? _kWizardCircleSlot : 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (isDone || isCurrent)
                          ? NafiaColors.brand
                          : context.nc.muted,
                      boxShadow: isCurrent
                          ? [
                              BoxShadow(
                                color: NafiaColors.brand.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: isDone
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 16,
                            )
                          : Text(
                              '${step + 1}',
                              style: NafiaNumberText.style(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isCurrent
                                    ? Colors.white
                                    : context.nc.textMuted,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                labels[step],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                  color: isCurrent
                      ? context.nc.textPrimary
                      : context.nc.textMuted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

/// A connector line that visibly grows/shrinks its brand-colored fill from one
/// end as [filled] flips, instead of snapping color — the "line animating
/// between steps" effect.
class _WizardAnimatedProgressLine extends StatelessWidget {
  final bool filled;

  const _WizardAnimatedProgressLine({required this.filled});

  @override
  Widget build(BuildContext context) {
    // `Positioned` children don't count toward a Stack's own size, so with the
    // fill as the *only* non-positioned child, the Stack (and thus the
    // background track) would collapse to the fill's own size — often zero.
    // DecoratedBox-with-child + Align sidesteps that: the background is sized
    // by the tight constraints flowing down from the outer SizedBox, always
    // full width, and the fill is positioned inside it independently.
    return SizedBox(
      height: _kWizardLineHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.nc.border),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: filled ? 1 : 0),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: t,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: NafiaColors.brand),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
