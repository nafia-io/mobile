import 'dart:math' as math;

import '../../utils/currency_format.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/insights_query.dart';
import '../../models/monthly_snapshot.dart';
import '../../models/spending_breakdown.dart';
import '../../models/tag.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/insights_filter_provider.dart';
import '../../providers/insights_provider.dart';
import '../../providers/monthly_summary_provider.dart';
import '../../utils/cashflow_window.dart';
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import 'connect_account_placeholder.dart';
import 'insights_tag_filter_sheet.dart';
import 'month_picker.dart';

import '../glass_card.dart';
class SnapshotsTab extends ConsumerWidget {
  final AccountsState accountsState;

  const SnapshotsTab({super.key, required this.accountsState});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (accountsConfirmedEmpty(accountsState)) {
      return const ConnectAccountPlaceholder(
        message: 'Link a bank account in Wallet to see your spending '
            'insights here.',
      );
    }

    final selectedMonth = ref.watch(selectedMonthProvider);
    final tagScope = ref.watch(insightsTagScopeProvider);
    final query = InsightsQuery(month: selectedMonth, tags: tagScope);
    final breakdownAsync = ref.watch(spendingBreakdownProvider(query));
    final snapshotAsync = ref.watch(monthlySnapshotProvider(query));

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: () async {
        ref.invalidate(spendingBreakdownProvider(query));
        ref.invalidate(monthlySnapshotProvider(query));
        ref.invalidate(cashflowHistoryProvider(tagScope));
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 20, 16, context.navBarClearance + 20),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const ScopeHeader(),
          const SizedBox(height: 16),
          breakdownAsync.when(
            loading: () => const _BreakdownSkeleton(),
            error: (_, __) => Padding(
              padding: const EdgeInsets.only(top: 24),
              child: FetchErrorState(
                title: 'Could not load spending data.',
                onRetry: () => ref.invalidate(spendingBreakdownProvider(query)),
              ),
            ),
            data: (breakdown) => breakdown.hasData
                ? _BreakdownContent(breakdown: breakdown)
                : _NoDataState(scoped: tagScope.isActive),
          ),
          const SizedBox(height: 12),
          snapshotAsync.when(
            loading: () => const _SnapshotGridSkeleton(),
            error: (_, __) => Padding(
              padding: const EdgeInsets.only(top: 24),
              child: FetchErrorState(
                title: 'Could not load your monthly snapshot.',
                onRetry: () => ref.invalidate(monthlySnapshotProvider(query)),
              ),
            ),
            data: (snap) => MonthlySnapshotCard(snapshot: snap),
          ),
          const SizedBox(height: 16),
          const _CashflowCard(),
        ],
      ),
    );
  }
}

// ── Scope header (month + tags) ───────────────────────────────────────────────

/// Shared motion for both pills — the same 260ms/easeOutCubic pairing
/// `NafiaSwitch`/`_kMotion`/`kNotificationCollapseDuration` already use
/// elsewhere in the app, so this doesn't invent a fourth speed.
const _kPillMotion = Duration(milliseconds: 260);
const _kPillCurve = Curves.easeOutCubic;

/// The month pill and the tag-filter pill beside it.
///
/// The pill sits *next to* the month rather than in the page header, because
/// month and tags are the same kind of thing here: two dimensions of "which
/// transactions am I looking at". Splitting them across two surfaces would make
/// one of them easy to forget you'd set.
///
/// Neither pill's width jumps as its state changes. The month pill resizes
/// through `AnimatedSize` when the label's length changes (e.g. "May 2026" →
/// "September 2026" is genuinely wider) instead of snapping; the tag pill's
/// label is fixed text ("Tags") with the count riding a small badge on the
/// icon instead of replacing the word, so its own box never changes size at
/// all — the actual fix for the jump, not just an animated cover for it.
/// There is deliberately no expanded row of selected-tag chips underneath:
/// the count on the pill, plus a long-press tooltip naming them, is the whole
/// story — a permanent block of chips/Clear/explainer text under two small
/// pills was heavier than the two pills it was explaining.
///
/// Public so it can be widget-tested directly — "the numbers are silently
/// scoped" is exactly the kind of thing that regresses invisibly.
class ScopeHeader extends ConsumerWidget {
  const ScopeHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedMonth = ref.watch(selectedMonthProvider);
    final scope = ref.watch(insightsTagScopeProvider);
    final allTags = ref.watch(cachedTagsProvider);
    final monthLabel = DateFormat('MMMM yyyy').format(selectedMonth);

    // Tags the scope names but the config can't resolve are still applied
    // server-side, so they're counted in the badge but can't be named in the
    // tooltip — same rule TagDots follows: never silently drop one, since that
    // would show a filtered figure with nothing to explain why it's small.
    final selectedNames = scope.tagIds
        .map((id) => allTags.where((t) => t.id == id).firstOrNull?.name)
        .whereType<String>()
        .toList();
    final unresolved = scope.tagIds.length - selectedNames.length;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Flexible with an ellipsised label: the month pill used to be the
        // only thing on this row and could take whatever width it wanted.
        // Now it shares the line, and "September 2026" at a large text scale
        // (or on a narrow device) overflows it — a caught regression, not a
        // hypothetical.
        Flexible(
          child: AnimatedSize(
            duration: _kPillMotion,
            curve: _kPillCurve,
            alignment: Alignment.center,
            child: _HeaderPill(
              onTap: () => showMonthPicker(context, ref, selectedMonth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      monthLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: context.nc.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        // Nothing to filter by is not a disabled button, it's no button — an
        // affordance that can only ever open an empty sheet is noise.
        if (allTags.isNotEmpty) ...[
          const SizedBox(width: 10),
          _TagFilterPill(
            key: const ValueKey('insightsTagFilterPill'),
            active: scope.isActive,
            count: scope.tagIds.length,
            tooltip: scope.isActive
                ? [
                    ...selectedNames,
                    if (unresolved > 0) '+$unresolved more',
                  ].join(', ')
                : null,
            onTap: () => _pick(context, ref, allTags, scope),
          ),
        ],
      ],
    );
  }

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    List<Tag> allTags,
    InsightsTagScope scope,
  ) async {
    final picked = await showInsightsTagFilterSheet(
      context,
      tags: allTags,
      selected: scope,
    );
    // Null is a dismissal — abandon, never "you meant none".
    if (picked != null) ref.read(insightsTagScopeProvider.notifier).set(picked);
  }
}

/// The month and tag affordances are the same pill, so they can't drift apart
/// into two heights or two corner radii the way two hand-rolled containers do.
class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
    required this.child,
    required this.onTap,
    this.active = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Shadow underneath, ink on top: a BoxShadow painted *inside* a Material
    // draws over that Material's own background instead of beneath it.
    // AnimatedContainer (not Container) so toggling `active` — the tag pill's
    // tint and shadow — eases in rather than snapping, matching the pill's own
    // AnimatedSize outside it.
    return AnimatedContainer(
      duration: _kPillMotion,
      curve: _kPillCurve,
      decoration: active
          ? BoxDecoration(
              color: NafiaColors.brand.withValues(alpha: isDark ? 0.22 : 0.10),
              borderRadius: BorderRadius.circular(20),
              // A small brand-tinted glow rather than the flat card shadow —
              // the active pill is already raised by colour, so this reads as
              // a glass highlight instead of floating it above its neighbor.
              boxShadow: [
                BoxShadow(
                  color: NafiaColors.brand.withValues(alpha: isDark ? 0.18 : 0.12),
                  blurRadius: 12,
                  spreadRadius: -4,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : glassSurfaceDecoration(context, radius: 20),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            // Matches the month pill exactly as it ships today — the two sit
            // side by side, so a different height on one reads as a mistake.
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The tag pill. Its label is always "Tags" — the count never replaces it,
/// it rides a small badge on the icon instead (the same corner-badge language
/// `_HeaderBadge`/notification unread dots already use), which is what keeps
/// this pill's own width constant whether it's showing 0, 1 or 12. A
/// long-press surfaces which tags via the platform tooltip, since removing
/// the always-visible chip row shouldn't mean removing the information
/// entirely — just not paying for it in permanent screen space.
class _TagFilterPill extends StatelessWidget {
  const _TagFilterPill({
    super.key,
    required this.active,
    required this.count,
    required this.tooltip,
    required this.onTap,
  });

  final bool active;
  final int count;
  /// Null when inactive — an empty tooltip message still shows an empty
  /// bubble on long-press, so this must be genuinely absent, not `''`.
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pill = _HeaderPill(
      active: active,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 17,
            height: 17,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedSwitcher(
                  duration: _kPillMotion,
                  switchInCurve: _kPillCurve,
                  switchOutCurve: _kPillCurve,
                  transitionBuilder: (child, anim) =>
                      FadeTransition(opacity: anim, child: child),
                  child: Icon(
                    active ? Icons.sell_rounded : Icons.sell_outlined,
                    key: ValueKey(active),
                    size: 17,
                    color: active ? NafiaColors.brand : context.nc.textSecondary,
                  ),
                ),
                // Positioned overflow doesn't add to the Stack's own box (that
                // box sizes to the Icon alone), so this never changes the
                // pill's layout width — only the corner badge fades in.
                if (active)
                  Positioned(
                    top: -5,
                    right: -7,
                    child: AnimatedOpacity(
                      duration: _kPillMotion,
                      curve: _kPillCurve,
                      opacity: 1,
                      child: _CountBadge(count: count),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          AnimatedDefaultTextStyle(
            duration: _kPillMotion,
            curve: _kPillCurve,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: active ? NafiaColors.brand : context.nc.textSecondary,
            ),
            child: const Text('Tags'),
          ),
        ],
      ),
    );

    return tooltip == null ? pill : Tooltip(message: tooltip!, child: pill);
  }
}

/// A small pill-shaped count badge, the same shape/ring convention
/// `_HeaderBadge` (Home's notification bell) uses, scaled down to sit on a
/// 17px icon instead of a 40px one.
class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 15),
      height: 15,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: NafiaColors.brand,
        borderRadius: BorderRadius.circular(7.5),
        // A ring in the pill's own background is what makes the badge read as
        // sitting *on* the icon rather than merging into it — same reasoning
        // as the notification list's `_IconWithBadge`.
        border: Border.all(color: context.nc.surface, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          height: 1,
          letterSpacing: -0.1,
        ),
      ),
    );
  }
}

// ── No data ───────────────────────────────────────────────────────────────────

class _NoDataState extends StatelessWidget {
  /// A month with no spend and a *filter* that matched nothing are two
  /// different situations, and the unscoped copy must not presume why the
  /// month is empty — a synced account with no spending yet is just as
  /// likely as one that isn't synced, so it says neither.
  final bool scoped;

  const _NoDataState({this.scoped = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            scoped
                ? Icons.sell_outlined
                : Icons.insert_chart_outlined_rounded,
            size: 48,
            color: context.nc.textMuted,
          ),
          const SizedBox(height: 12),
          Text(
            scoped ? 'Nothing tagged this month' : 'No spending this month',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            scoped
                ? 'No spending this month carries any of the tags you picked.\n'
                    'Try another month, or clear the filter.'
                : 'Once transactions come in for this month, they\'ll show up here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: context.nc.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Skeletons ──────────────────────────────────────────────────────────────────

/// Shared shimmer wrapper — pulses [child]'s opacity, matching the skeleton
/// treatment used across the rest of the app (see TransactionSkeleton).
class _SkeletonPulse extends StatefulWidget {
  final Widget child;

  const _SkeletonPulse({required this.child});

  @override
  State<_SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<_SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.3, end: 0.7).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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

Widget _skelBox(BuildContext context, double w, double h, {double radius = 8}) {
  return Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: context.nc.borderLight,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class _BreakdownSkeleton extends StatelessWidget {
  const _BreakdownSkeleton();

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: glassSurfaceDecoration(context, radius: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _skelBox(context, 150, 15, radius: 6),
            const SizedBox(height: 8),
            _skelBox(context, 110, 12, radius: 6),
            const SizedBox(height: 20),
            Center(
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                for (int i = 0; i < 5; i++)
                  _skelBox(context, i.isEven ? 90.0 : 70.0, 13, radius: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SnapshotGridSkeleton extends StatelessWidget {
  const _SnapshotGridSkeleton();

  Widget _tile(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: glassSurfaceDecoration(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _skelBox(context, 70, 11, radius: 6),
          const SizedBox(height: 8),
          _skelBox(context, 60, 20, radius: 6),
          const SizedBox(height: 8),
          _skelBox(context, 90, 11, radius: 6),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(
      child: Column(
        children: [
          Row(children: [_tile(context), const SizedBox(width: 12), _tile(context)]),
          const SizedBox(height: 12),
          Row(children: [_tile(context), const SizedBox(width: 12), _tile(context)]),
        ],
      ),
    );
  }
}

class _CashflowSkeleton extends StatelessWidget {
  const _CashflowSkeleton();

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _skelBox(context, 150, 15, radius: 6),
          const SizedBox(height: 6),
          _skelBox(context, 170, 12, radius: 6),
          const SizedBox(height: 18),
          for (int i = 0; i < 7; i++) ...[
            Row(
              children: [
                _skelBox(context, 24, 11, radius: 4),
                const SizedBox(width: 10),
                Expanded(child: _skelBox(context, double.infinity, 18, radius: 6)),
              ],
            ),
            if (i < 6) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

// ── Spending breakdown card ───────────────────────────────────────────────────

class _BreakdownContent extends ConsumerStatefulWidget {
  final SpendingBreakdown breakdown;

  const _BreakdownContent({required this.breakdown});

  @override
  ConsumerState<_BreakdownContent> createState() => _BreakdownContentState();
}

class _BreakdownContentState extends ConsumerState<_BreakdownContent> {
  final _touchedIndex = ValueNotifier<int?>(null);
  final _stackKey = GlobalKey();
  final _chartBoxKey = GlobalKey();
  List<GlobalKey> _legendKeys = [];

  @override
  void dispose() {
    _touchedIndex.dispose();
    super.dispose();
  }

  List<GlobalKey> _keysFor(int length) {
    if (_legendKeys.length != length) {
      _legendKeys = List.generate(length, (_) => GlobalKey());
    }
    return _legendKeys;
  }

  int? _legendIndexAt(Offset globalPosition) {
    for (var i = 0; i < _legendKeys.length; i++) {
      final box =
          _legendKeys[i].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final local = box.globalToLocal(globalPosition);
      if ((Offset.zero & box.size).contains(local)) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.breakdown.categories;
    final keys = _keysFor(cats.length);
    final categoryNames = ref.watch(categoryNamesProvider);
    // The server converts every figure into the reporting currency at read time and
    // tells us which one — `currencyFormatFor(null)` is USD for everyone.
    final currencyFmt =
        currencyFormatFor(widget.breakdown.currency, decimalDigits: 0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Stack(
        key: _stackKey,
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Spending Breakdown',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${cats.length} ${cats.length == 1 ? 'category' : 'categories'}'
                ' · ${widget.breakdown.incomplete ? '—' : currencyFmt.format(widget.breakdown.totalExpenses)} spent',
                style: TextStyle(
                  fontSize: 12,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              ValueListenableBuilder<int?>(
                valueListenable: _touchedIndex,
                builder: (_, touched, __) => Column(
                  children: [
                    SizedBox(
                      key: _chartBoxKey,
                      height: 200,
                      child: PieChart(
                        PieChartData(
                          pieTouchData: PieTouchData(
                            touchCallback: (event, response) {
                              if (!event.isInterestedForInteractions ||
                                  response == null ||
                                  response.touchedSection == null) {
                                _touchedIndex.value = null;
                              } else {
                                _touchedIndex.value = response
                                    .touchedSection!.touchedSectionIndex;
                              }
                            },
                          ),
                          sectionsSpace: 3,
                          centerSpaceRadius: 60,
                          sections: List.generate(cats.length, (i) {
                            final cat = cats[i];
                            return PieChartSectionData(
                              color: _categoryColor(cat.categoryId),
                              value: cat.totalSpent,
                              radius: i == touched ? 46 : 34,
                              showTitle: false,
                            );
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // Long-press (rather than a raw pointer-down) so this
                      // claims the gesture arena only once the hold is
                      // deliberate — a quick swipe over the legend exceeds
                      // touch slop before the deadline and cancels, leaving
                      // the enclosing scroll view free to handle it normally
                      // instead of fighting with it.
                      onLongPressStart: (details) => _touchedIndex.value =
                          _legendIndexAt(details.globalPosition),
                      onLongPressMoveUpdate: (details) => _touchedIndex.value =
                          _legendIndexAt(details.globalPosition),
                      onLongPressEnd: (_) => _touchedIndex.value = null,
                      onLongPressCancel: () => _touchedIndex.value = null,
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < cats.length; i++)
                            ConstrainedBox(
                              key: keys[i],
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: _LegendItem(
                                cat: cats[i],
                                displayName:
                                    categoryNames[cats[i].categoryName] ??
                                        cats[i].categoryName,
                                highlighted: i == touched,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Leader-line callout, painted as the Stack's last child so it
          // always renders above the legend below it, regardless of overlap.
          // Wrapped in Positioned.fill so the nested Stack below (whose
          // children are all Positioned) gets the bounded constraints it
          // needs from the outer Stack's already-resolved size.
          Positioned.fill(
            child: ValueListenableBuilder<int?>(
              valueListenable: _touchedIndex,
              builder: (_, touched, __) {
                if (touched == null) return const SizedBox.shrink();
                final chartBox =
                    _chartBoxKey.currentContext?.findRenderObject()
                        as RenderBox?;
                final stackBox = _stackKey.currentContext?.findRenderObject()
                    as RenderBox?;
                if (chartBox == null ||
                    stackBox == null ||
                    !chartBox.attached ||
                    !stackBox.attached) {
                  return const SizedBox.shrink();
                }
                final callout = _buildPieCallout(
                  cats: cats,
                  touchedIndex: touched,
                  size: chartBox.size,
                  categoryNames: categoryNames,
                  currencyFmt: currencyFmt,
                );
                if (callout == null) return const SizedBox.shrink();

                final chartOrigin =
                    chartBox.localToGlobal(Offset.zero, ancestor: stackBox);
                final absLabelX = chartOrigin.dx + callout.label.dx;

                return IgnorePointer(
                  child: Stack(
                    // The callout bubble sits outside the pie's touched
                    // radius and can land past this Stack's fitted bounds
                    // (it's sized by Positioned.fill, not by its Positioned
                    // children) — without this it gets hard-clipped there
                    // and disappears behind the card edge.
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: chartOrigin.dx,
                        top: chartOrigin.dy,
                        width: chartBox.size.width,
                        height: chartBox.size.height,
                        child: CustomPaint(
                          painter: _PieCalloutLinePainter(callout),
                        ),
                      ),
                      Positioned(
                        left: callout.rightSide ? absLabelX + 6 : null,
                        right: callout.rightSide
                            ? null
                            : stackBox.size.width - absLabelX + 6,
                        top: chartOrigin.dy + callout.label.dy,
                        child: FractionalTranslation(
                          translation: const Offset(0, -0.5),
                          child: _PieCalloutBubble(callout: callout),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pie callout (leader-line label) ──────────────────────────────────────────
//
// Titles drawn inside a slice get clipped/illegible on small wedges, so the
// touched section's value is shown in a small bubble outside the pie,
// connected back to the slice by a short leader line — the classic
// "exploded label" treatment for narrow pie slices.

const _kPieCenterSpaceRadius = 60.0;
const _kPieTouchedRadius = 46.0;
const _kCalloutEdgeGap = 4.0;
const _kCalloutBendLength = 20.0;
const _kCalloutLabelGap = 8.0;

class _PieCallout {
  final Offset edge;
  final Offset bend;
  final Offset label;
  final bool rightSide;
  final Color color;
  final String name;
  final String amount;

  const _PieCallout({
    required this.edge,
    required this.bend,
    required this.label,
    required this.rightSide,
    required this.color,
    required this.name,
    required this.amount,
  });
}

/// Mirrors fl_chart's own section-angle math (see
/// [PieChartPainter.getBadgeOffsets] in the fl_chart source) so the leader
/// line starts exactly at the touched slice's outer edge.
_PieCallout? _buildPieCallout({
  required List<CategoryBreakdown> cats,
  required int touchedIndex,
  required Size size,
  required Map<String, String> categoryNames,
  required NumberFormat currencyFmt,
}) {
  if (touchedIndex < 0 || touchedIndex >= cats.length) return null;
  final total = cats.fold<double>(0, (s, c) => s + c.totalSpent);
  if (total <= 0) return null;

  var startDeg = 0.0;
  for (var i = 0; i < touchedIndex; i++) {
    startDeg += 360 * (cats[i].totalSpent / total);
  }
  final sweepDeg = 360 * (cats[touchedIndex].totalSpent / total);
  final midRad = (startDeg + sweepDeg / 2) * math.pi / 180;
  final dir = Offset(math.cos(midRad), math.sin(midRad));
  final center = Offset(size.width / 2, size.height / 2);

  final outer = _kPieCenterSpaceRadius + _kPieTouchedRadius;
  final edge = center + dir * (outer + _kCalloutEdgeGap);
  final bend = center + dir * (outer + _kCalloutEdgeGap + _kCalloutBendLength);
  final rightSide = dir.dx >= 0;
  final label =
      bend + Offset(rightSide ? _kCalloutLabelGap : -_kCalloutLabelGap, 0);

  final cat = cats[touchedIndex];
  return _PieCallout(
    edge: edge,
    bend: bend,
    label: label,
    rightSide: rightSide,
    color: _categoryColor(cat.categoryId),
    name: categoryNames[cat.categoryName] ?? cat.categoryName,
    // A category short a dropped bucket shows "—" rather than an understated slice
    // value; the slice's own size is already only as good as the data behind it.
    amount: cat.incomplete ? '—' : currencyFmt.format(cat.totalSpent),
  );
}

class _PieCalloutLinePainter extends CustomPainter {
  final _PieCallout callout;

  const _PieCalloutLinePainter(this.callout);

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = callout.color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(callout.edge.dx, callout.edge.dy)
      ..lineTo(callout.bend.dx, callout.bend.dy)
      ..lineTo(callout.label.dx, callout.label.dy);
    canvas.drawPath(path, linePaint);
    canvas.drawCircle(callout.edge, 2.5, Paint()..color = callout.color);
  }

  @override
  bool shouldRepaint(covariant _PieCalloutLinePainter oldDelegate) => true;
}

class _PieCalloutBubble extends StatelessWidget {
  final _PieCallout callout;

  const _PieCalloutBubble({required this.callout});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        // Fixed dark scrim rather than context.nc.textPrimary: that token
        // flips to a near-white color in dark mode, which combined with
        // this bubble's hardcoded white text made the label unreadable.
        color: NafiaColors.textPrimary.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            callout.name,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.white70,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            callout.amount,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final CategoryBreakdown cat;
  final String displayName;
  final bool highlighted;

  const _LegendItem({
    required this.cat,
    required this.displayName,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    final color = _categoryColor(cat.categoryId);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: RichText(
            overflow: TextOverflow.ellipsis,
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$displayName ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: highlighted
                        ? context.nc.textPrimary
                        : context.nc.textSecondary,
                  ),
                ),
                TextSpan(
                  text: '${cat.percentage.round()}%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: highlighted ? color : context.nc.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Monthly snapshot cards ────────────────────────────────────────────────────

/// The four stat tiles (income / spent / net / sadaqah) and their month-over-month
/// deltas, in the reporting currency the server converted them into.
///
/// Public so it can be widget-tested directly — the currency and the "—" blanking
/// are exactly the kind of thing that regresses silently.
class MonthlySnapshotCard extends StatelessWidget {
  final MonthlySnapshot snapshot;

  const MonthlySnapshotCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final snap = snapshot;
    final currencyFmt = currencyFormatFor(snapshot.currency, decimalDigits: 0);

    /// A month that dropped a bucket for want of a rate is *short*, not approximate,
    /// so the figure is blanked rather than understated — and `_pctChange` already
    /// returns null for such a month, which blanks the delta with it.
    String money(double v) => snap.current.incomplete ? '—' : currencyFmt.format(v);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SnapshotTile(
                label: 'Monthly Income',
                amount: money(snap.current.income),
                changePct: snap.incomeChangePct,
                positiveIsGood: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SnapshotTile(
                label: 'Total Spent',
                amount: money(snap.current.expenses),
                changePct: snap.expensesChangePct,
                positiveIsGood: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _SnapshotTile(
                label: 'Net Saved',
                amount: money(snap.current.netFlow),
                changePct: snap.netFlowChangePct,
                positiveIsGood: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SnapshotTile(
                label: 'Sadaqah Given',
                amount: money(snap.current.sadaqah),
                changePct: snap.sadaqahChangePct,
                positiveIsGood: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  final String label;
  final String amount;
  final double? changePct;
  final bool positiveIsGood;

  const _SnapshotTile({
    required this.label,
    required this.amount,
    required this.changePct,
    required this.positiveIsGood,
  });

  @override
  Widget build(BuildContext context) {
    final pct = changePct;
    final hasPrevious = pct != null;
    final isPositive = pct != null && pct > 0;
    final isNeutral = pct != null && pct == 0;
    final isGood = !hasPrevious || isNeutral
        ? null
        : positiveIsGood
            ? isPositive
            : !isPositive;

    final changeColor = isGood == null || isNeutral
        ? context.nc.textMuted
        : isGood
            ? context.nc.positive
            : context.nc.negative;

    final changeLabel = !hasPrevious
        ? 'New this month'
        : isNeutral
            ? '+0% vs last mo.'
            : '${isPositive ? '+' : ''}${pct.toStringAsFixed(1)}% vs last mo.';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: glassSurfaceDecoration(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: context.nc.textMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.5,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            changeLabel,
            style: TextStyle(
              fontSize: 11,
              color: changeColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Category color ────────────────────────────────────────────────────────────

const _kCategoryPalette = [
  Color(0xFF4F46E5),
  Color(0xFF059669),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFF7C3AED),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
  Color(0xFFDC2626),
  Color(0xFFEA580C),
];

Color _categoryColor(String categoryId) =>
    _kCategoryPalette[categoryId.hashCode.abs() % _kCategoryPalette.length];

// ── Cashflow bar chart ────────────────────────────────────────────────────────

class _CashflowCard extends ConsumerWidget {
  const _CashflowCard();

  static const _kMonthAbbr = [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keyed on the scope alone — this is a whole-history read, so keying it by
    // the selected month would refetch the identical series on every month tap.
    final tagScope = ref.watch(insightsTagScopeProvider);
    final cashflowAsync = ref.watch(cashflowHistoryProvider(tagScope));
    final selectedMonth = ref.watch(selectedMonthProvider);

    return cashflowAsync.when(
      loading: () => _buildCard(context, child: const _CashflowSkeleton()),
      error: (_, __) => _buildCard(context,
        child: SizedBox(
          height: 120,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: 32,
                  color: context.nc.textMuted,
                ),
                const SizedBox(height: 6),
                Text(
                  'Cashflow unavailable',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.nc.textMuted,
                  ),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(cashflowHistoryProvider(tagScope)),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(color: NafiaColors.brand, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (summaries) {
        final sorted = [...summaries]
          ..sort((a, b) => a.month.compareTo(b.month));
        final visibleMonths = windowAroundMonth(sorted, selectedMonth);

        if (visibleMonths.isEmpty) {
          return _buildCard(context,
            child: SizedBox(
              height: 120,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 36,
                      color: context.nc.textMuted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tagScope.isActive
                          ? 'Nothing tagged in these months'
                          : 'No cashflow data yet',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return _buildCard(context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cashflow · Last ${visibleMonths.length} '
                '${visibleMonths.length == 1 ? 'month' : 'months'}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                // The scope header is well above this card once the page is
                // scrolled, so the subtitle carries the reminder — a month
                // whose bar has gone empty because nothing in it is tagged
                // reads as broken otherwise.
                tagScope.isActive
                    ? 'Income vs. Expenses vs. Sadaqah · tagged only'
                    : 'Income vs. Expenses vs. Sadaqah',
                style: TextStyle(
                  fontSize: 12,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              for (final s in visibleMonths) ...[
                _CashflowMonthRow(
                  monthLabel: _kMonthAbbr[s.month.month],
                  summary: s,
                  currency: ref.watch(primaryCurrencyProvider),
                  isSelected: s.month.year == selectedMonth.year &&
                      s.month.month == selectedMonth.month,
                  onSelectMonth: () => ref
                      .read(selectedMonthProvider.notifier)
                      .setMonth(s.month),
                ),
                if (s != visibleMonths.last) const SizedBox(height: 12),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  _CashflowLegendDot(color: context.nc.brandAccent, label: 'Income'),
                  const SizedBox(width: 16),
                  const _CashflowLegendDot(color: NafiaColors.gold, label: 'Expenses'),
                  const SizedBox(width: 16),
                  const _CashflowLegendDot(
                    color: NafiaColors.brandViolet,
                    label: 'Sadaqah',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _buildCard(BuildContext context, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: child,
    );
  }
}

/// A single month's horizontal bar, split into segments proportional to
/// income, expenses, and sadaqah relative to each other for that month.
/// Tapping a segment pops up a tooltip with its amount and share of the
/// month's total; tapping the month label jumps the rest of the tab
/// (breakdown, snapshot) to that month.
class _CashflowMonthRow extends StatelessWidget {
  final String monthLabel;
  final MonthlySummary summary;
  final bool isSelected;
  final VoidCallback onSelectMonth;

  /// The reporting currency. `/insights/cashflow` returns a bare array, so it
  /// carries no currency of its own — but every figure in it is already converted
  /// into this one server-side.
  final String? currency;

  const _CashflowMonthRow({
    required this.monthLabel,
    required this.summary,
    required this.isSelected,
    required this.onSelectMonth,
    required this.currency,
  });

  static const _kMinSegmentFlex = 20;
  static const _kFlexScale = 1000;

  @override
  Widget build(BuildContext context) {
    final income = summary.totalIncome.abs();
    final expenses = summary.totalExpenses.abs();
    final sadaqah = summary.totalSadaqah.abs();
    final total = income + expenses + sadaqah;

    final segments = <_CashflowSegment>[
      if (income > 0)
        _CashflowSegment(context.nc.brandAccent, 'Income', income),
      if (expenses > 0)
        _CashflowSegment(NafiaColors.gold, 'Expenses', expenses),
      if (sadaqah > 0)
        _CashflowSegment(NafiaColors.brandViolet, 'Sadaqah', sadaqah),
    ];

    return Stack(
      // The highlight is painted in a Positioned that overflows the row's
      // own bounds (via clipBehavior: none) so it gets breathing room around
      // the label and bar without the row itself growing — the Column's
      // inter-row spacing is unaffected since Stack sizes to the Padding
      // child, not the overflowing Positioned.
      clipBehavior: Clip.none,
      children: [
        if (isSelected)
          Positioned(
            left: -12,
            right: -12,
            top: -4,
            bottom: -4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.nc.brandAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onSelectMonth,
                child: SizedBox(
                  width: 32,
                  child: Text(
                    monthLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? context.nc.brandAccent
                          : context.nc.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 18,
                    child: total <= 0
                        ? Container(color: context.nc.muted)
                        : Row(
                            children: [
                              for (final seg in segments)
                                Expanded(
                                  flex: (seg.amount / total * _kFlexScale)
                                      .round()
                                      .clamp(_kMinSegmentFlex, _kFlexScale),
                                  child: Tooltip(
                                    triggerMode: TooltipTriggerMode.tap,
                                    message: '${seg.label} · '
                                        '${summary.incomplete ? '—' : _amountLabel(seg.amount, currency)} · '
                                        '${(seg.amount / total * 100).round()}%',
                                    textStyle: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: BoxDecoration(
                                      // Same fixed dark scrim as the pie
                                      // callout bubble — context.nc.textPrimary
                                      // inverts to near-white in dark mode and
                                      // would hide this tooltip's hardcoded
                                      // white text.
                                      color: NafiaColors.textPrimary
                                          .withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Container(color: seg.color),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Cashflow is a bare array server-side, so it carries no currency of its own —
  /// but every figure in it is already converted into the reporting currency, which
  /// is what [primaryCurrency] is. Passing null here rendered dollars for everyone.
  static String _amountLabel(double v, String? primaryCurrency) =>
      formatAmount(v, primaryCurrency, decimalDigits: 0);
}

class _CashflowSegment {
  final Color color;
  final String label;
  final double amount;

  const _CashflowSegment(this.color, this.label, this.amount);
}

class _CashflowLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _CashflowLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: context.nc.textMuted,
          ),
        ),
      ],
    );
  }
}
