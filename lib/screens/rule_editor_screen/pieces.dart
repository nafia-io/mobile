part of '../rule_editor_screen.dart';

/// Wraps a condition row so it slides + fades in on insert and collapses out on
/// remove. The bottom gap lives inside the transform so it shrinks with the row.
class _AnimatedConditionSlot extends StatefulWidget {
  final Widget child;
  final bool removing;
  final bool animateIn;
  final VoidCallback onRemoved;

  const _AnimatedConditionSlot({
    super.key,
    required this.child,
    required this.removing,
    required this.onRemoved,
    this.animateIn = true,
  });

  @override
  State<_AnimatedConditionSlot> createState() => _AnimatedConditionSlotState();
}

class _AnimatedConditionSlotState extends State<_AnimatedConditionSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: _kMotion,
      value: widget.animateIn ? 0 : 1,
    );
    _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    if (widget.animateIn) _c.forward();
  }

  @override
  void didUpdateWidget(covariant _AnimatedConditionSlot old) {
    super.didUpdateWidget(old);
    if (widget.removing && !old.removing) {
      _c.reverse().whenCompleteOrCancel(() {
        if (mounted) widget.onRemoved();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _curve,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: _curve,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.06),
            end: Offset.zero,
          ).animate(_curve),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _Segment<T> {
  final T value;
  final String label;
  const _Segment(this.value, this.label);
}

/// A compact segmented control with a single sliding indicator behind the
/// selected segment. Used for Match all/any and the 3-way sadaqah select.
class _SegmentedPill<T> extends StatelessWidget {
  final T value;
  final List<_Segment<T>> segments;
  final ValueChanged<T> onChanged;
  final double segmentWidth;

  const _SegmentedPill({
    required this.value,
    required this.segments,
    required this.onChanged,
    this.segmentWidth = 52,
  });

  @override
  Widget build(BuildContext context) {
    final selectedIndex = segments.indexWhere((s) => s.value == value);
    return Container(
      width: segmentWidth * segments.length,
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: _kMotion,
            curve: Curves.easeOutCubic,
            alignment: Alignment(
              segments.length == 1
                  ? 0
                  : (selectedIndex / (segments.length - 1)) * 2 - 1,
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / segments.length,
              heightFactor: 1,
              child: Container(
                decoration: glassSurfaceDecoration(
                  context,
                  radius: 7,
                  shadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < segments.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(segments[i].value),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: _kMotion,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: i == selectedIndex
                              ? NafiaColors.brand
                              : context.nc.textMuted,
                        ),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        child: Text(segments[i].label),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The rule's tag action, as a row inside the shared "Then" [GroupedCard].
class _TagsGroupedRow extends ConsumerWidget {
  final List<String> tagIds;
  final VoidCallback onTap;

  const _TagsGroupedRow({required this.tagIds, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolved = ref.watch(tagsProvider).resolve(tagIds);

    return GroupedActionRow(
      icon: Icons.sell_outlined,
      iconColor: NafiaColors.brand,
      title: 'Tags',
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (resolved.isEmpty)
            Text(
              'None',
              style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
            )
          else
            Flexible(
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 6,
                runSpacing: 6,
                children: [for (final t in resolved) TagChip(tag: t)],
              ),
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: context.nc.textMuted,
          ),
        ],
      ),
    );
  }
}

/// The rule read back as a sentence, live, above the controls that build it.
class _RuleSentence extends StatelessWidget {
  final RuleCondition condition;
  final String? Function(RuleField, String)? labelFor;

  const _RuleSentence({required this.condition, this.labelFor});

  @override
  Widget build(BuildContext context) {
    final incomplete = condition.conditions.any((c) => !c.isComplete);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: NafiaColors.brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NafiaColors.brand.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'THIS RULE SAYS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: context.nc.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            incomplete
                ? 'Fill in the blanks below to finish this rule.'
                : ruleSummary(condition, labelFor: labelFor),
            style: TextStyle(
              fontSize: 14.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: incomplete
                  ? context.nc.textSecondary
                  : context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// What a rule can make a matching transaction. `follow` leaves it to the
/// category's own default.
enum _RuleType {
  follow(
    'Default',
    'Default — follows the category',
    'Follows the category',
    Icons.receipt_long_outlined,
  ),
  normal(
    'Normal',
    'Normal',
    'Counted as income or spending',
    Icons.receipt_long_outlined,
  ),
  sadaqah(
    'Sadaqah',
    'Sadaqah',
    'Counted as sadaqah',
    Icons.volunteer_activism_outlined,
  ),
  ignored(
    'Ignored',
    'Ignored',
    'Left out of income and spending',
    Icons.visibility_off_outlined,
  );

  const _RuleType(this.label, this.pickerLabel, this.explanation, this.icon);
  final String label;
  final String pickerLabel;
  final String explanation;
  final IconData icon;
}
