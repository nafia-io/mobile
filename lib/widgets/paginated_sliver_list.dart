import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Builds one loaded row for [PaginatedSliverList].
typedef PaginatedItemBuilder<T> =
    Widget Function(BuildContext context, T item, int index);

/// How many rows from the end of the currently-revealed window the next page
/// starts loading. Mirrors the wallet transaction list's trigger so both
/// lists fetch ahead of the scroll edge instead of at it.
const int kPaginatedLoadAheadRows = 5;

/// A lazily-revealed list rendered as slivers.
///
/// Built to sit *below* a fixed hero/overview inside a [CustomScrollView] so
/// aggregate figures never live inside the endless-scroll region (the pattern
/// GoalsScreen / DeenScreen use). The caller wires up only three things:
///
///  * [items] — the full set the provider already holds in memory,
///  * [itemBuilder] — how to render one row,
///  * [skeletonBuilder] — what a single loading row looks like.
///
/// Everything else is handled here: the first-load skeleton block
/// ([isInitialLoading]), the [emptyBuilder] / [errorBuilder] states, the
/// trailing "loading more" skeletons, and the scroll-ahead trigger.
///
/// Paging is *progressive over an in-memory list*: [pageSize] rows are shown
/// at first and another [pageSize] is revealed each time the user nears the
/// end, with a short [revealDelay] so the trailing skeleton reads as
/// intentional rather than a flash. The public surface (item / skeleton /
/// empty / error builders) is deliberately the same shape a real
/// page-by-page endpoint would need, so swapping the internals later doesn't
/// touch call sites.
///
/// Give the widget a [Key] tied to whatever selects [items] (e.g. a tab) so a
/// context switch remounts it and resets the reveal window; optimistic edits
/// that grow or shrink [items] in place never reset it — they just clamp.
class PaginatedSliverList<T> extends StatefulWidget {
  const PaginatedSliverList({
    super.key,
    required this.items,
    required this.itemBuilder,
    required this.skeletonBuilder,
    required this.emptyBuilder,
    this.errorBuilder,
    this.hasError = false,
    this.isInitialLoading = false,
    this.pageSize = 12,
    this.initialSkeletonCount = 4,
    this.padding = EdgeInsets.zero,
    this.itemSpacing = 12,
    this.loadAheadRows = kPaginatedLoadAheadRows,
    this.revealDelay = const Duration(milliseconds: 280),
  }) : assert(pageSize > 0);

  /// The full, already-loaded list. This widget shows a growing prefix of it.
  final List<T> items;
  final PaginatedItemBuilder<T> itemBuilder;

  /// Builds one loading row — used both for the first-load block and the
  /// trailing "loading more" rows. Should match the real row's footprint.
  final WidgetBuilder skeletonBuilder;

  /// Shown (inside [padding]) when [items] is empty and nothing failed.
  final WidgetBuilder emptyBuilder;

  /// Shown (inside [padding]) when [hasError] is set and [items] is empty.
  /// Falls back to [emptyBuilder] when omitted.
  final WidgetBuilder? errorBuilder;

  final bool hasError;
  final bool isInitialLoading;

  /// Rows revealed per page.
  final int pageSize;

  /// Skeleton rows shown during the first load.
  final int initialSkeletonCount;

  final EdgeInsets padding;
  final double itemSpacing;
  final int loadAheadRows;

  /// Kept on screen with the trailing skeletons before the next page appears.
  final Duration revealDelay;

  @override
  State<PaginatedSliverList<T>> createState() => _PaginatedSliverListState<T>();
}

class _PaginatedSliverListState<T> extends State<PaginatedSliverList<T>> {
  late int _revealed = widget.pageSize;
  bool _loadingMore = false;

  int get _total => widget.items.length;
  int get _visible => math.min(_revealed, _total);
  bool get _hasMore => _revealed < _total;

  @override
  void didUpdateWidget(covariant PaginatedSliverList<T> old) {
    super.didUpdateWidget(old);
    // The list only shifts under us via optimistic edits (create / delete /
    // contribute). Never snap back to the first page for those — clamp so a
    // shrunk list can't leave a stale reveal count, and let a real context
    // switch reset things by remounting on a changed key.
    if (_revealed > _total && _total > 0) {
      _revealed = math.max(_total, widget.pageSize);
    }
    if (_loadingMore && !_hasMore) _loadingMore = false;
  }

  void _maybeLoadMore(int builtIndex) {
    if (_loadingMore || !_hasMore) return;
    if (builtIndex < _visible - widget.loadAheadRows) return;
    _loadingMore = true;
    // Deferred past this frame: itemBuilder runs inside the sliver's own
    // layout pass, so calling setState synchronously here would rebuild
    // mid-layout.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.revealDelay > Duration.zero) {
        await Future<void>.delayed(widget.revealDelay);
      }
      if (!mounted) return;
      setState(() {
        _revealed = math.min(_revealed + widget.pageSize, _total);
        _loadingMore = false;
      });
    });
  }

  Widget _withSpacing(Widget child, {required bool last}) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : widget.itemSpacing),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    if (widget.isInitialLoading) {
      return SliverPadding(
        padding: widget.padding,
        sliver: SliverList.builder(
          itemCount: widget.initialSkeletonCount,
          itemBuilder: (context, i) => _withSpacing(
            widget.skeletonBuilder(context),
            last: i == widget.initialSkeletonCount - 1,
          ),
        ),
      );
    }

    if (widget.items.isEmpty) {
      final builder = widget.hasError
          ? (widget.errorBuilder ?? widget.emptyBuilder)
          : widget.emptyBuilder;
      return SliverPadding(
        padding: widget.padding,
        sliver: SliverToBoxAdapter(child: builder(context)),
      );
    }

    final trailingSkeletons = _loadingMore
        ? math.min(3, _total - _revealed)
        : 0;
    final childCount = _visible + trailingSkeletons;

    return SliverPadding(
      padding: widget.padding,
      sliver: SliverList.builder(
        itemCount: childCount,
        itemBuilder: (context, i) {
          final last = i == childCount - 1;
          if (i >= _visible) {
            return _withSpacing(widget.skeletonBuilder(context), last: last);
          }
          _maybeLoadMore(i);
          return _withSpacing(
            widget.itemBuilder(context, widget.items[i], i),
            last: last,
          );
        },
      ),
    );
  }
}
