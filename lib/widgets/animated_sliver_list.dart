import 'package:flutter/material.dart';

/// The app-wide motion for a single list row appearing or leaving: 260ms on
/// `Curves.easeOutCubic`, the same pairing `NafiaSwitch.duration`, the rule
/// editor's `_kMotion` and `kNotificationCollapseDuration` already use. One
/// constant so a new animated list never invents a fourth speed.
const Duration kListItemMotion = Duration(milliseconds: 260);

/// Wraps one list row so it **slides + fades in** when it's inserted and
/// **collapses out** when it's removed, instead of the row popping in or
/// vanishing outright. This is the generalisation of the rule editor's
/// `_AnimatedConditionSlot` — the app's standard "things being added and
/// removed from a list" motion.
///
/// The parent owns the row's lifecycle: it keeps the slot mounted while
/// [removing] plays and only drops it from its data once [onRemoved] fires.
/// [AnimatedSliverList] does exactly that; a hand-rolled `Column`/`ListView`
/// can drive [AnimatedListSlot] the same way if it manages its own keys.
///
///  * [animateIn] — false for rows already on screen when the list first
///    mounts (opening a screen shouldn't stagger-animate its existing
///    content), true for every row added afterwards.
///  * [removing] — flip true to play the exit; [onRemoved] is called once it
///    finishes so the parent can splice the row out. Flipping it back to
///    false mid-exit (a row re-added before it finished leaving) springs it
///    back open.
///  * [bottomGap] — inter-row spacing, kept *inside* the collapsing transform
///    so it shrinks together with the row rather than leaving a static gap.
class AnimatedListSlot extends StatefulWidget {
  final Widget child;
  final bool removing;
  final bool animateIn;
  final VoidCallback onRemoved;
  final Duration duration;
  final double bottomGap;

  const AnimatedListSlot({
    super.key,
    required this.child,
    required this.removing,
    required this.onRemoved,
    this.animateIn = true,
    this.duration = kListItemMotion,
    this.bottomGap = 0,
  });

  @override
  State<AnimatedListSlot> createState() => _AnimatedListSlotState();
}

class _AnimatedListSlotState extends State<AnimatedListSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: widget.animateIn ? 0 : 1,
    );
    _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    if (widget.removing) {
      // Mounted already leaving: a row that was drawn as a plain row until now (a lazy list only
      // wraps the rows that leave). It starts fully open and plays its exit from there.
      _c.value = 1;
      _playExit();
    } else if (widget.animateIn) {
      _c.forward();
    }
  }

  void _playExit() {
    _c.reverse().whenCompleteOrCancel(() {
      // `whenCompleteOrCancel` also fires when a re-add cancels the reverse
      // (via `_c.forward()` below), so confirm the collapse actually landed
      // and the parent still wants this row gone before splicing it out.
      if (mounted && widget.removing && _c.status == AnimationStatus.dismissed) {
        widget.onRemoved();
      }
    });
  }

  @override
  void didUpdateWidget(covariant AnimatedListSlot old) {
    super.didUpdateWidget(old);
    if (widget.removing && !old.removing) {
      _playExit();
    } else if (!widget.removing && old.removing) {
      // Re-added before its exit finished — spring it back open.
      _c.forward();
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
            padding: EdgeInsets.only(bottom: widget.bottomGap),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A [SliverList] whose rows animate in and out as [items] changes — the
/// standard for a small, provider-driven list where a create / delete /
/// status change should read as motion rather than the list snapping to a
/// new length (Amanah's outstanding debts/loans, and anything shaped like
/// it). Rows are matched across rebuilds by [keyOf], so a row is only
/// considered "new" or "gone" when its key genuinely appears or disappears;
/// an in-place field change (a contribution, a rename) just rebuilds that
/// row with no animation.
///
/// Not a replacement for [PaginatedSliverList] — that one is for long,
/// lazily-revealed lists. This one holds every row in the tree at once (plus,
/// briefly, the ones on their way out), which is the right trade for a
/// handful of rows and the wrong one for hundreds.
///
/// A row present at first mount is **not** animated in. The empty ↔
/// first-row boundary is left to the caller (that transition usually swaps
/// the whole surrounding layout — an overview card, a section label, an
/// empty state — so animating the row alone there would look worse, not
/// better); this widget animates every add and remove *while the list stays
/// non-empty*, which is the case that actually recurs.
class AnimatedSliverList<T> extends StatefulWidget {
  final List<T> items;
  final Object Function(T item) keyOf;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final EdgeInsets padding;
  final double itemSpacing;
  final Duration duration;

  const AnimatedSliverList({
    super.key,
    required this.items,
    required this.keyOf,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
    this.itemSpacing = 12,
    this.duration = kListItemMotion,
  });

  @override
  State<AnimatedSliverList<T>> createState() => _AnimatedSliverListState<T>();
}

class _Entry<T> {
  _Entry(this.key, this.item, {this.entering = false});
  final Object key;
  T item;
  bool entering;
  bool exiting = false;
}

/// The matching/diffing rules [AnimatedSliverList] and [AnimatedItemGroup]
/// both need: new keys are added (animating in, unless this is the first
/// sync), vanished keys are marked `exiting` and kept in their old slot until
/// their collapse finishes, survivors have their item refreshed and are
/// re-ordered to match [items]. Mutates [entries] in place.
void _resyncEntries<T>({
  required List<_Entry<T>> entries,
  required List<T> items,
  required Object Function(T item) keyOf,
  required bool firstSync,
}) {
  final byKey = {for (final e in entries) e.key: e};
  final oldIndex = <Object, int>{
    for (var i = 0; i < entries.length; i++) entries[i].key: i,
  };

  final nextKeys = <Object>{};
  final next = <_Entry<T>>[];
  for (final item in items) {
    final k = keyOf(item);
    nextKeys.add(k);
    final existing = byKey[k];
    if (existing != null) {
      existing.item = item;
      existing.exiting = false;
      next.add(existing);
    } else {
      next.add(_Entry<T>(k, item, entering: !firstSync));
    }
  }

  // Rows whose key is gone: keep them, in their old slot, collapsing out.
  final leaving = entries.where((e) => !nextKeys.contains(e.key)).toList()
    ..sort((a, b) => (oldIndex[a.key] ?? 0).compareTo(oldIndex[b.key] ?? 0));
  for (final e in leaving) {
    e.exiting = true;
    final at = (oldIndex[e.key] ?? next.length).clamp(0, next.length);
    next.insert(at, e);
  }

  entries
    ..clear()
    ..addAll(next);
}

class _AnimatedSliverListState<T> extends State<AnimatedSliverList<T>> {
  final List<_Entry<T>> _entries = [];
  bool _firstSync = true;

  @override
  void initState() {
    super.initState();
    _resync();
  }

  @override
  void didUpdateWidget(covariant AnimatedSliverList<T> old) {
    super.didUpdateWidget(old);
    _resync();
  }

  void _resync() {
    _resyncEntries(
      entries: _entries,
      items: widget.items,
      keyOf: widget.keyOf,
      firstSync: _firstSync,
    );
    _firstSync = false;
  }

  void _remove(Object key) {
    if (!mounted) return;
    setState(() => _entries.removeWhere((e) => e.key == key));
  }

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: widget.padding,
      sliver: SliverList.builder(
        itemCount: _entries.length,
        findChildIndexCallback: (key) {
          final value = (key as ValueKey).value;
          final i = _entries.indexWhere((e) => e.key == value);
          return i < 0 ? null : i;
        },
        itemBuilder: (context, i) {
          final entry = _entries[i];
          return AnimatedListSlot(
            key: ValueKey(entry.key),
            duration: widget.duration,
            animateIn: entry.entering,
            removing: entry.exiting,
            onRemoved: () => _remove(entry.key),
            bottomGap: i == _entries.length - 1 ? 0 : widget.itemSpacing,
            child: widget.itemBuilder(context, entry.item),
          );
        },
      ),
    );
  }
}

/// [AnimatedSliverList]'s counterpart for a plain (non-sliver) group of rows
/// — a `Column` inside an ordinary container (a glass card, for instance)
/// rather than a whole screen built as a `CustomScrollView`. Same matching/
/// diffing rules (see [_resyncEntries]), same per-row motion — just embedded
/// wherever a `Column` already was, e.g. the Assets section's card so a newly
/// added asset slides and fades into the list instead of just appearing.
///
/// [itemBuilder] is handed `isLast` (true for the row currently at the
/// bottom of the animated group, including a row that's mid-exit) so a
/// caller drawing its own inter-row divider can suppress the final one — the
/// same "divider only between rows" rule [_AccountsSection]/[_AssetsSection]
/// already follow, now divider and row collapse together on removal instead
/// of leaving an orphaned line behind.
class AnimatedItemGroup<T> extends StatefulWidget {
  final List<T> items;
  final Object Function(T item) keyOf;
  final Widget Function(BuildContext context, T item, bool isLast) itemBuilder;
  final Duration duration;

  const AnimatedItemGroup({
    super.key,
    required this.items,
    required this.keyOf,
    required this.itemBuilder,
    this.duration = kListItemMotion,
  });

  @override
  State<AnimatedItemGroup<T>> createState() => _AnimatedItemGroupState<T>();
}

class _AnimatedItemGroupState<T> extends State<AnimatedItemGroup<T>> {
  final List<_Entry<T>> _entries = [];
  bool _firstSync = true;

  @override
  void initState() {
    super.initState();
    _resync();
  }

  @override
  void didUpdateWidget(covariant AnimatedItemGroup<T> old) {
    super.didUpdateWidget(old);
    _resync();
  }

  void _resync() {
    _resyncEntries(
      entries: _entries,
      items: widget.items,
      keyOf: widget.keyOf,
      firstSync: _firstSync,
    );
    _firstSync = false;
  }

  void _remove(Object key) {
    if (!mounted) return;
    setState(() => _entries.removeWhere((e) => e.key == key));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < _entries.length; i++)
          AnimatedListSlot(
            key: ValueKey(_entries[i].key),
            duration: widget.duration,
            animateIn: _entries[i].entering,
            removing: _entries[i].exiting,
            onRemoved: () => _remove(_entries[i].key),
            child: widget.itemBuilder(
              context,
              _entries[i].item,
              i == _entries.length - 1,
            ),
          ),
      ],
    );
  }
}
