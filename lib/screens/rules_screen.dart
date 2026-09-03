import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/categories_provider.dart';
import '../providers/rules_provider.dart';
import '../providers/tags_provider.dart';
import '../widgets/categorization_banner.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/rules/rule_card.dart';
import '../widgets/rules/rule_skeleton.dart';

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
    await ref.read(rulesProvider.notifier).reorder(ids);
  }

  @override
  Widget build(BuildContext context) {
    final rulesState = ref.watch(rulesProvider);
    final categoriesConfig = ref.watch(categoriesConfigProvider);
    final categories = categoriesConfig.categories;
    final tags = ref.watch(tagsProvider);
    final rules = rulesState.rules.toList()
      ..sort((a, b) => a.priority.compareTo(b.priority));
    final isLoading = rulesState.isLoading && rules.isEmpty;
    final hasError = !isLoading && rulesState.error != null && rules.isEmpty;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: AppBar(
        backgroundColor: context.nc.scaffold,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: context.nc.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Rules',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        centerTitle: false,
      ),
      body: Column(
        children: [
          const CategorizationBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: context.nc.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Rules run top to bottom. The first match wins.',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                ),
              ],
            ),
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
                ? _EmptyState(onCreate: () => _createRule(context))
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
                                          color: Colors.black.withValues(alpha: 0.16 * t),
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
                      final target = categories
                          .where((c) => c.id == rule.actions.setCategory)
                          .firstOrNull;
                      return Padding(
                        key: ValueKey(rule.id),
                        padding: const EdgeInsets.only(bottom: _kRuleCardGap),
                        child: Dismissible(
                          key: ValueKey('dismiss_${rule.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: NafiaColors.negative,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.white,
                            ),
                          ),
                          confirmDismiss: (_) async {
                            final confirmed = await showConfirmationSheet(
                              context,
                              title: 'Delete this rule?',
                              body:
                                  'Transactions it already categorized keep their category — only future matching stops. This cannot be undone.',
                              confirmLabel: 'Delete',
                              destructive: true,
                            );
                            return confirmed == true;
                          },
                          onDismissed: (_) =>
                              ref.read(rulesProvider.notifier).delete(rule.id),
                          child: RuleCard(
                            rule: rule,
                            targetCategory: target,
                            tags: tags.resolve(rule.actions.addTags),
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
        onTap: () => _createRule(context),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyState({required this.onCreate});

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
              'Automate categorization by matching a merchant name.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create your first rule'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The editor opens directly on one blank "Merchant contains" row — with the
/// DSL reduced to a single condition kind there's nothing to choose up front.
void _createRule(BuildContext context) => context.push('/rules/new');
