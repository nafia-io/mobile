part of '../home_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Quick Actions
// ─────────────────────────────────────────────────────────────────────────────

class QuickActions extends ConsumerWidget {
  final VoidCallback onBillsTap;
  final VoidCallback onBudgetsTap;
  final VoidCallback onGoalsTap;
  final VoidCallback onReportsTap;

  const QuickActions({
    super.key,
    required this.onBillsTap,
    required this.onBudgetsTap,
    required this.onGoalsTap,
    required this.onReportsTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Bills due in the server's look-ahead window — the same count the Upcoming
    // Bills tile prints, so the pill and the tile can never disagree. (Not the
    // listed rows: the server caps those.)
    final billsDue = ref.watch(upcomingBillsProvider.select((s) => s.dueCount));
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(6, 18, 6, 16),
      borderRadius: BorderRadius.circular(24),
      child: Row(
        children: [
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.bills,
              label: 'Bills',
              color: NafiaColors.gold,
              badgeCount: billsDue,
              onTap: onBillsTap,
            ),
          ),
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.budgets,
              label: 'Budgets',
              color: NafiaColors.brand,
              onTap: onBudgetsTap,
            ),
          ),
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.goals,
              label: 'Goals',
              color: context.nc.violet,
              onTap: onGoalsTap,
            ),
          ),
          Expanded(
            child: _QuickActionItem(
              feature: FeatureIcon.reports,
              label: 'Reports',
              color: const Color(0xFF0D9488),
              onTap: onReportsTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  final FeatureIcon feature;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  /// A small gold count on the badge's corner; 0 draws nothing.
  final int badgeCount;

  const _QuickActionItem({
    required this.feature,
    required this.label,
    required this.color,
    this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      scale: 0.92,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              // The count overhangs the badge's corner.
              clipBehavior: Clip.none,
              children: [
                FeatureIconBadge(feature: feature, color: color),
                if (badgeCount > 0)
                  Positioned(
                    top: -5,
                    right: -6,
                    child: _CountPill(count: badgeCount),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: context.nc.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The count on a quick action's badge — gold, ringed in the card's own
/// surface so it reads as sitting on the badge rather than merging into it.
/// Capped at "9+" for display only.
class _CountPill extends StatelessWidget {
  final int count;

  const _CountPill({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('home-bills-count'),
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: NafiaColors.gold,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.nc.surface, width: 2),
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overview — Budgets / Goals / Upcoming Bills, three equally-weighted
// full-width tiles (all three are full-fledged features, so none is styled
// bigger than the others the way the old Budgets-hero-plus-a-side-by-side-row
// layout did). The user can drag any tile by its handle to reorder the
// stack; the order is persisted locally via [HomeBentoOrderPref] so it
// survives an app restart. The drag motion mirrors the Rules screen's
// reorderable list (see `screens/rules_screen.dart`) — an explicit handle
// rather than a whole-tile long-press, since the whole tile is already a tap
// target that navigates to the full screen.
// ─────────────────────────────────────────────────────────────────────────────

/// Vertical gap between overview tiles. Lives here because the reorder
/// `proxyDecorator` needs it to keep its shadow clipped to the tile and out
/// of the gap that rides along in the drag proxy — same reasoning as Rules
/// screen's `_kRuleCardGap`.
const double _kBentoTileGap = 12;

/// A neighbouring tile that moves less than this between two frames counts as
/// standing still. Flutter eases a displaced tile with `easeInOut`, so its very
/// first and very last frames crawl; without a floor those would read as the
/// slide starting or stopping a second time.
const double _kSlideEpsilon = 0.25;

class HomeOverviewBento extends StatefulWidget {
  const HomeOverviewBento({super.key, @visibleForTesting this.tileBuilder});

  /// Stands in for the real tiles, which read providers that reach the network.
  @visibleForTesting
  final Widget Function(HomeBentoTile tile)? tileBuilder;

  @override
  State<HomeOverviewBento> createState() => _HomeOverviewBentoState();
}

class _HomeOverviewBentoState extends State<HomeOverviewBento>
    with SingleTickerProviderStateMixin {
  final List<HomeBentoTile> _order = [...HomeBentoOrderPref.current];

  // ── Drag haptics ──────────────────────────────────────────────────────────
  // A pickup and a drop are just the list's own start/end callbacks. The tick
  // *between* them — a tile making room as the held one passes over it — has no
  // callback: the list keeps its insertion slot private. So rather than
  // re-derive Flutter's slot rule (and drift from it), we watch the effect: when
  // a neighbouring tile starts sliding, the layout has changed, and that is the
  // moment to tick. Tiles are found by GlobalKey; the held one lives in the
  // overlay while it is lifted and is skipped.
  final GlobalKey _listKey = GlobalKey(debugLabel: 'bento-list');
  final Map<HomeBentoTile, GlobalKey> _tileKeys = {
    for (final t in HomeBentoTile.values)
      t: GlobalKey(debugLabel: 'bento-${t.name}'),
  };
  late final Ticker _slideWatcher;
  HomeBentoTile? _held;
  final Map<HomeBentoTile, double> _lastTop = {};
  final Map<HomeBentoTile, int> _lastDirection = {};

  @override
  void initState() {
    super.initState();
    _slideWatcher = createTicker((_) => _watchNeighbours());
  }

  @override
  void dispose() {
    _slideWatcher.dispose();
    super.dispose();
  }

  void _onPickup(int index) {
    HapticFeedback.mediumImpact();
    _held = _order[index];
    _lastDirection.clear();
    _lastTop.clear();
    for (final tile in _order) {
      final top = _topOf(tile);
      if (top != null) _lastTop[tile] = top;
    }
    if (!_slideWatcher.isActive) _slideWatcher.start();
  }

  void _onDrop(int index) {
    _stopWatching();
    HapticFeedback.lightImpact();
  }

  /// Idempotent. Also the only exit for a drag that is cancelled, which the
  /// list reports through no callback at all — see [_DragProxyLifetime].
  void _stopWatching() {
    if (_slideWatcher.isActive) _slideWatcher.stop();
    _held = null;
  }

  /// Where [tile]'s top edge sits inside the list, or null if it can't be read
  /// (not mounted, or currently lifted into the overlay).
  double? _topOf(HomeBentoTile tile) {
    final box = _tileKeys[tile]?.currentContext?.findRenderObject();
    final list = _listKey.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        list is! RenderBox ||
        !box.attached ||
        !list.attached) {
      return null;
    }
    return box.localToGlobal(Offset.zero, ancestor: list).dy;
  }

  void _watchNeighbours() {
    var slid = false;
    for (final tile in _order) {
      if (tile == _held) continue;
      final top = _topOf(tile);
      if (top == null) continue;
      final last = _lastTop[tile];
      _lastTop[tile] = top;
      if (last == null) continue;
      final dy = top - last;
      if (dy.abs() < _kSlideEpsilon) continue;
      // A tile only ever alternates between resting and one tile-height aside,
      // so each new slide runs opposite to its last — a change of direction is
      // a new slide, and steady motion in one direction is the same slide.
      final direction = dy.sign.toInt();
      if (direction != _lastDirection[tile]) slid = true;
      _lastDirection[tile] = direction;
    }
    if (slid) HapticFeedback.selectionClick();
  }

  void _reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    setState(() {
      final tile = _order.removeAt(oldIndex);
      _order.insert(newIndex, tile);
    });
    HomeBentoOrderPref.save(_order);
  }

  Widget _tileFor(HomeBentoTile tile) {
    final override = widget.tileBuilder;
    if (override != null) return override(tile);
    switch (tile) {
      case HomeBentoTile.budgets:
        return const _BudgetsBentoTile();
      case HomeBentoTile.goals:
        return const _GoalsBentoTile();
      case HomeBentoTile.bills:
        return const _BillsBentoTile();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      key: _listKey,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      buildDefaultDragHandles: false,
      itemCount: _order.length,
      onReorder: _reorder,
      onReorderStart: _onPickup,
      onReorderEnd: _onDrop,
      // Lift the dragged tile onto a shadowed proxy instead of the default
      // bare white Material flash — same treatment as Rules screen's
      // ReorderableListView, just against this screen's own tile radius/gap.
      proxyDecorator: (child, index, animation) {
        return _DragProxyLifetime(
          onGone: _stopWatching,
          child: AnimatedBuilder(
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
                      bottom: _kBentoTileGap,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          borderRadius: BorderRadius.circular(22),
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
          ),
        );
      },
      itemBuilder: (context, i) {
        final tile = _order[i];
        return Padding(
          key: ValueKey(tile),
          padding: const EdgeInsets.only(bottom: _kBentoTileGap),
          // Long-press anywhere on the tile starts the drag — no visible
          // handle. A plain ReorderableDragStartListener would start a drag
          // on the very first pixel of movement and beat the tile's own tap
          // navigation to the arena; the "Delayed" variant waits out a
          // long-press first, so a quick tap still opens the full screen and
          // only a held touch picks the tile up.
          child: ReorderableDelayedDragStartListener(
            index: i,
            child: KeyedSubtree(key: _tileKeys[tile], child: _tileFor(tile)),
          ),
        );
      },
    );
  }
}

/// Reports when a drag's lifted proxy leaves the overlay.
///
/// `onReorderEnd` covers a normal release, but a drag that is *cancelled* (the
/// system takes the touch) reports nothing — the list just drops its overlay
/// entry. The proxy being disposed is the one signal both endings share, so the
/// haptic watcher hangs its shutdown on it rather than trusting the callbacks
/// alone and risking a ticker that burns frames until the screen is closed.
class _DragProxyLifetime extends StatefulWidget {
  const _DragProxyLifetime({required this.onGone, required this.child});

  final VoidCallback onGone;
  final Widget child;

  @override
  State<_DragProxyLifetime> createState() => _DragProxyLifetimeState();
}

class _DragProxyLifetimeState extends State<_DragProxyLifetime> {
  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    widget.onGone();
    super.dispose();
  }
}

/// Shared chrome for a bento tile: icon badge + title + chevron header, then
/// tile-specific [child] content. The whole tile is one tap target that
/// navigates to the relevant full screen; a long-press instead starts a
/// reorder drag (see `ReorderableDelayedDragStartListener` in
/// [HomeOverviewBento]).
class _BentoTile extends StatelessWidget {
  final VoidCallback onTap;
  final FeatureIcon feature;
  final Color iconColor;
  final String label;
  final Widget child;

  const _BentoTile({
    required this.onTap,
    required this.feature,
    required this.iconColor,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      tint: iconColor,
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                FeatureIconBadge(
                  feature: feature,
                  color: iconColor,
                  size: 34,
                  iconSize: 20,
                  borderRadius: BorderRadius.circular(10),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.nc.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// The headline figure on every overview tile — one scale, so Budgets, Goals
/// and Upcoming Bills read as siblings.
TextStyle _tileFigureStyle(BuildContext context) => GoogleFonts.fraunces(
  fontSize: 24,
  fontWeight: FontWeight.w600,
  color: context.nc.textPrimary,
  letterSpacing: -0.3,
);

TextStyle _tileCaptionStyle(BuildContext context) =>
    TextStyle(fontSize: 12, color: context.nc.textSecondary);
