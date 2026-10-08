import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../providers/paged_notifier.dart';
import '../utils/calendar_date.dart';
import 'animated_sliver_list.dart' show AnimatedListSlot;
import 'category_detail/category_detail_widgets.dart' show CategoryEmptyBox;
import 'empty_state_placeholder.dart';
import 'transaction_skeletons.dart';

/// A server-paged list ([PagedState]) as slivers, to sit at the foot of a screen's `CustomScrollView`:
/// a label with a count, then — as the state says — a skeleton block, an error, an empty state, or the
/// rows grouped under day headers with skeleton rows at the end while the next page loads.
///
/// The screen owns the scroll: it asks its notifier to `loadMore()` when the list nears its end, as the
/// wallet does. One widget for every such list (a category's transactions, a goal's contributions), so
/// they look and load alike; a list only says how to draw a row ([itemBuilder]) and what day it belongs to.
///
/// A row leaves with the app's standard exit (`AnimatedListSlot`: it slides, fades and collapses)
/// instead of vanishing. The notifier marks it ([PagedState.removing], by [keyOf]) and this plays the
/// exit, then tells the notifier through [onRemoved] to drop it; a day header whose last row is
/// leaving collapses with it. Only rows that are leaving are wrapped, so a long list stays cheap.
class PagedListSlivers<T> extends StatelessWidget {
  final PagedState<T> state;
  final DateTime Function(T item) dateOf;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// What identifies a row, to match it against [PagedState.removing]. Null: rows cannot leave animated.
  final Object Function(T item)? keyOf;

  /// A leaving row has finished its exit (the notifier's `finishRemoval`).
  final ValueChanged<Object>? onRemoved;
  final String emptySubtitle;
  final String emptyTitle;
  final String label;

  /// The whole section is left out when the list has loaded and has nothing in it (no label, no empty
  /// state): for a list that is not worth a heading until it has something to show.
  final bool hideWhenEmpty;

  /// Space under the last row. The default clears the app's floating bottom bar.
  final double? bottomPadding;

  const PagedListSlivers({
    super.key,
    required this.state,
    required this.dateOf,
    required this.itemBuilder,
    this.keyOf,
    this.onRemoved,
    required this.emptySubtitle,
    this.emptyTitle = 'No transactions yet',
    this.label = 'TRANSACTIONS',
    this.hideWhenEmpty = false,
    this.bottomPadding,
  });

  static String _dateLabel(DateTime date) => relativeDayLabel(date, (d) {
    final pattern = d.year == DateTime.now().year ? 'EEEE, MMMM d' : 'EEEE, MMMM d, yyyy';
    return DateFormat(pattern).format(d);
  });

  /// The flat list of things to draw: day headers, rows, and trailing skeletons. A header is marked
  /// `collapsing` when every row under it is leaving, so it can leave with them.
  static List<Object> buildItems<T>(
    List<T> rows,
    DateTime Function(T) dateOf,
    bool isLoadingMore, {
    bool Function(T)? isLeaving,
  }) {
    final items = <Object>[];
    String? lastLabel;
    var headerAt = -1;
    var allLeaving = true;
    void closeGroup() {
      if (headerAt >= 0 && allLeaving) items[headerAt] = _Header((items[headerAt] as _Header).label, collapsing: true);
    }

    for (final row in rows) {
      final label = _dateLabel(dateOf(row));
      if (label != lastLabel) {
        closeGroup();
        items.add(_Header(label));
        headerAt = items.length - 1;
        allLeaving = true;
        lastLabel = label;
      }
      if (isLeaving == null || !isLeaving(row)) allLeaving = false;
      items.add(row as Object);
    }
    closeGroup();
    if (isLoadingMore) {
      for (var i = 0; i < 3; i++) {
        items.add(const _SkeletonSentinel());
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final s = state;
    if (hideWhenEmpty && !s.isLoading && s.items.isEmpty && s.error == null) {
      return const SliverToBoxAdapter(key: Key('paged-list-hidden'), child: SizedBox.shrink());
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
            child: Row(
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: nc.textMuted, letterSpacing: 1.1),
                ),
                if (!s.isLoading && s.items.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    key: const Key('paged-list-count'),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: nc.muted, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      '${s.items.length}${s.hasMore ? '+' : ''}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: nc.textMuted),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (s.isLoading)
          SliverPadding(
            key: const Key('paged-list-loading'),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: i % 4 == 0 ? SkeletonDateHeader(wide: i == 0) : const TransactionSkeleton(),
                ),
                childCount: 8,
              ),
            ),
          )
        // SliverFillRemaining + Center rather than a boxed-in adapter: the empty/error state sits in
        // whatever space is left, not pinned under the label.
        else if (s.error != null && s.items.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 40),
              child: Center(child: CategoryEmptyBox(icon: Icons.wifi_off_rounded, message: 'Could not load transactions')),
            ),
          )
        else if (s.items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
              child: Center(
                child: EmptyStatePlaceholder(icon: Icons.receipt_long_outlined, title: emptyTitle, subtitle: emptySubtitle),
              ),
            ),
          )
        else
          Builder(
            builder: (context) {
              final key = keyOf;
              final items = buildItems<T>(
                s.items,
                dateOf,
                s.isLoadingMore,
                isLeaving: key == null ? null : (row) => s.removing.contains(key(row)),
              );
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding ?? MediaQuery.of(context).padding.bottom + 120),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((_, i) {
                    final item = items[i];
                    if (item is _Header) {
                      final header = Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 4 : 20, bottom: 10),
                        child: Text(
                          item.label,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: nc.textSecondary, letterSpacing: 0.2),
                        ),
                      );
                      return item.collapsing
                          ? AnimatedListSlot(key: ValueKey('leaving-header-${item.label}'), removing: true, animateIn: false, onRemoved: () {}, child: header)
                          : header;
                    }
                    if (item is _SkeletonSentinel) {
                      return const Padding(padding: EdgeInsets.only(bottom: 10), child: TransactionSkeleton());
                    }
                    final row = item as T;
                    final rowKey = key?.call(row);
                    if (rowKey != null && s.removing.contains(rowKey)) {
                      // The row's own gap collapses with it, so the rows below close up smoothly.
                      return AnimatedListSlot(
                        key: ValueKey('leaving-$rowKey'),
                        removing: true,
                        animateIn: false,
                        bottomGap: 8,
                        onRemoved: () => onRemoved?.call(rowKey),
                        child: itemBuilder(context, row),
                      );
                    }
                    return Padding(padding: const EdgeInsets.only(bottom: 8), child: itemBuilder(context, row));
                  }, childCount: items.length),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Header {
  final String label;
  final bool collapsing;
  const _Header(this.label, {this.collapsing = false});
}

class _SkeletonSentinel {
  const _SkeletonSentinel();
}
