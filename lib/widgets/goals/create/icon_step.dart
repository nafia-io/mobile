import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../donations/donations_widgets.dart';
import '../../goal_icon.dart';
import '../../tap_scale_button.dart';
import 'create_widgets.dart';

/// Question 2 (saving): what it is for. Tapping an icon is the answer: it also names the goal, and
/// the flow moves on at once ([onPicked]).
class GoalIconStep extends ConsumerStatefulWidget {
  final VoidCallback onPicked;
  const GoalIconStep({super.key, required this.onPicked});

  @override
  ConsumerState<GoalIconStep> createState() => _GoalIconStepState();
}

class _GoalIconStepState extends ConsumerState<GoalIconStep> {
  bool _islamic = true;

  @override
  void initState() {
    super.initState();
    // Coming back to the question on an everyday icon shows that tab.
    final icon = ref.read(goalDraftProvider).icon;
    if (icon != null) _islamic = icon.islamic;
  }

  @override
  Widget build(BuildContext context) {
    final picked = ref.watch(goalDraftProvider.select((d) => d.icon));
    final icons = _islamic ? GoalIcon.islamicIcons : GoalIcon.everydayIcons;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CreateHeading(
          title: 'What is it for?',
          subtitle: 'Pick the closest one. You can rename it next.',
        ),
        const SizedBox(height: 16),
        SlidingSegmentedControl(
          labels: const ['Islamic', 'Everyday'],
          selectedIndex: _islamic ? 0 : 1,
          onChanged: (i) => setState(() => _islamic = i == 0),
          height: 46,
          fontSize: 13,
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.02,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final i in icons)
              _IconTile(
                key: Key('goal-icon-${i.slug}'),
                icon: i,
                selected: picked == i,
                onTap: () {
                  ref.read(goalDraftProvider.notifier).pickIcon(i);
                  widget.onPicked();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _IconTile extends StatelessWidget {
  final GoalIcon icon;
  final bool selected;
  final VoidCallback onTap;
  const _IconTile({super.key, required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      selected: selected,
      label: icon.label,
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: selected ? nc.brandLight : nc.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: NafiaShadows.card,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GoalIconBadge(icon: icon, size: 52),
              const SizedBox(height: 8),
              Text(
                icon.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? nc.brandAccent : nc.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
