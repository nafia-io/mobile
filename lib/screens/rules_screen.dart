import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/rule.dart';
import '../providers/accounts_provider.dart';
import '../providers/subscription_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/rules_provider.dart';
import '../providers/tags_provider.dart';
import '../widgets/categorization_banner.dart';
import '../widgets/dismissible_info_banner.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/rules/rule_card.dart';
import '../widgets/rules/rule_skeleton.dart';
import '../widgets/top_toast.dart';

/// Vertical gap between rule cards. Lives here because the reorder
/// `proxyDecorator` needs it to keep its shadow/fill clipped to the card and
/// out of the gap that rides along in the drag proxy.
const double _kRuleCardGap = 10;

class RulesScreen extends ConsumerStatefulWidget {
  const RulesScreen({super.key});

  @override
  ConsumerState<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends ConsumerState<RulesScreen> {
  Future<void> _reorder(
    List<String> orderedRuleIds,
    int oldIndex,
    int newIndex,
  ) async {
    final ids = [...orderedRuleIds];
    if (newIndex > oldIndex) newIndex -= 1;
    final id = ids.removeAt(oldIndex);
    ids.insert(newIndex, id);
    final ok = await ref.read(rulesProvider.notifier).reorder(ids);
    if (!ok && mounted) {
      showTopToast(context, message: "Couldn't save the new order.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final rulesState = ref.watch(rulesProvider);
    final categoriesConfig = ref.watch(categoriesConfigProvider);
    final categories = categoriesConfig.categories;
    final subcategories = categoriesConfig.subcategories;
    final tags = ref.watch(tagsProvider);
    // Auto-fetches on first watch. Only needed to name the goal chip on a card.
    final goals = ref.watch(goalsProvider).goals;
    final accounts = ref.watch(accountsProvider).accounts;
    final accountsById = {for (final a in accounts) a.id: a.name};
    final categoriesById = {for (final c in categories) c.id: c.name};
    String? labelFor(RuleField field, String id) => switch (field) {
      RuleField.account => accountsById[id],
      RuleField.category => categoriesById[id],
      _ => null,
    };
    final rules = rulesState.rules.toList()
      ..sort((a, b) => a.priority.compareTo(b.priority));
    final isLoading = rulesState.isLoading && rules.isEmpty;
    final hasError = !isLoading && rulesState.error != null && rules.isEmpty;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Rules'),
      body: Column(
        children: [
          const SizedBox(height: NafiaAppBar.bodyGap),
          const CategorizationBanner(),
          const DismissibleInfoBanner(
            storageKey: 'rules_action_composition',
            message:
                'Rules run top to bottom, but only actions of the same kind compete — '
                'the top match sets each one, while different actions from other '
                'rules still apply.',
            margin: EdgeInsets.fromLTRB(20, 0, 20, 8),
          ),
          Expanded(
            child: isLoading
                ? const RuleSkeletonList()
                : hasError
                ? Center(
                    child: FetchErrorState(
                      onRetry: () => ref.read(rulesProvider.notifier).fetch(),
                    ),
                  )
                : rules.isEmpty
                ? const _EmptyState()
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    buildDefaultDragHandles: false,
                    itemCount: rules.length,
                    onReorder: (oldIndex, newIndex) => _reorder(
                      rules.map((r) => r.id).toList(),
                      oldIndex,
                      newIndex,
                    ),
                    // Lift the dragged card onto a shadowed proxy instead of the
                    // default bare white Material flash. The shadow/fill is
                    // clipped to the card itself (a Stack with the decoration
                    // Positioned to stop 10px short of the bottom) so the
                    // inter-card gap that rides along in the drag proxy stays
                    // transparent rather than showing a white strip.
                    proxyDecorator: (child, index, animation) {
                      return AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (context, c) {
                          final t = Curves.easeOut.transform(animation.value);
                          return Transform.scale(
                            scale: 1 + 0.02 * t,
                            child: Stack(
                              children: [
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  bottom: _kRuleCardGap,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: context.nc.muted,
                                      borderRadius: BorderRadius.circular(16),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.16 * t,
                                          ),
                                          blurRadius: 18 * t,
                                          offset: Offset(0, 6 * t),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                c!,
                              ],
                            ),
                          );
                        },
                      );
                    },
                    itemBuilder: (context, i) {
                      final rule = rules[i];
                      final targetSub = rule.actions.setSubcategory == null
                          ? null
                          : subcategories
                                .where(
                                  (s) => s.id == rule.actions.setSubcategory,
                                )
                                .firstOrNull;
                      final target = categories
                          .where((c) => c.id == rule.actions.setCategory)
                          .firstOrNull;
                      final goal = goals
                          .where((g) => g.id == rule.actions.linkGoal)
                          .firstOrNull;
                      return Padding(
                        key: ValueKey(rule.id),
                        padding: const EdgeInsets.only(bottom: _kRuleCardGap),
                        child: ReorderRevertSlide(
                          revertSeq: rulesState.reorderRevertSeq,
                          priority: rule.priority,
                          // Deletion lives in the editor (its AppBar trash
                          // icon), not a list swipe — matching Categories and
                          // Tags.
                          child: RuleCard(
                            rule: rule,
                            targetCategory: target,
                            targetSubcategoryName: targetSub?.name,
                            tags: tags.resolve(rule.actions.addTags),
                            targetGoal: goal,
                            labelFor: labelFor,
                            onToggle: (v) => ref
                                .read(rulesProvider.notifier)
                                .setEnabled(rule.id, v),
                            onTap: () => context.push('/rules/${rule.id}'),
                            // Explicit handle — a long-press anywhere on the card
                            // used to start a drag and fight the tap-to-edit.
                            dragHandle: ReorderableDragStartListener(
                              index: i,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 8,
                                ),
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  size: 20,
                                  color: context.nc.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingAddButton(
        enabled: !ref.watch(isReadOnlyProvider),
        onTap: () => _createRule(context),
      ),
    );
  }
}

/// Slides a rule card back to its slot after a *failed* reorder — a plain data
/// reorder isn't animated by `ReorderableListView`, so a rollback would
/// otherwise snap. Only fires when [revertSeq] changes (a revert just landed)
/// **and** this card's [priority] moved; the smooth optimistic drop path never
/// bumps the seq, so it's untouched.
class ReorderRevertSlide extends StatefulWidget {
  final int revertSeq;
  final int priority;
  final Widget child;

  const ReorderRevertSlide({
    super.key,
    required this.revertSeq,
    required this.priority,
    required this.child,
  });

  @override
  State<ReorderRevertSlide> createState() => ReorderRevertSlideState();
}

class ReorderRevertSlideState extends State<ReorderRevertSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );
  final GlobalKey _key = GlobalKey();

  double _fromDy = 0;
  int _seenSeq = 0;
  int _lastPriority = 0;
  // Fallback row extent until the card has been measured once.
  double _rowExtent = 132;

  @override
  void initState() {
    super.initState();
    _seenSeq = widget.revertSeq;
    _lastPriority = widget.priority;
    _c.value = 1; // at rest — no offset
  }

  @override
  void didUpdateWidget(covariant ReorderRevertSlide oldWidget) {
    super.didUpdateWidget(oldWidget);

    // The element hasn't rebuilt yet, so this reads the card's *current*
    // on-screen height — a good estimate of one row's travel per slot.
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    final h = box?.size.height;
    if (h != null && h > 0) _rowExtent = h + _kRuleCardGap;

    final reverted = widget.revertSeq != _seenSeq;
    if (reverted && widget.priority != _lastPriority) {
      _fromDy = (_lastPriority - widget.priority) * _rowExtent;
      _c
        ..value = 0
        ..forward();
    }
    _seenSeq = widget.revertSeq;
    _lastPriority = widget.priority;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (context, child) => Transform.translate(
        key: _key,
        offset: Offset(0, _fromDy * (1 - _t.value)),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bolt_outlined, size: 40, color: context.nc.textMuted),
            const SizedBox(height: 12),
            Text(
              'No rules yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Set one up once and every matching transaction sorts itself from here on, inshaAllah.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The editor opens directly on one blank "Description or merchant contains" row — with the
/// DSL reduced to a single condition kind there's nothing to choose up front.
void _createRule(BuildContext context) => context.push('/rules/new');
