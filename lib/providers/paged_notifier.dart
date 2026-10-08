import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A list loaded a page at a time from the server: what is loaded so far, and where it stands.
class PagedState<T> {
  final List<T> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String? error;

  /// Keys of rows that are leaving: still in [items], drawn playing their exit, and dropped by
  /// [PagedNotifier.finishRemoval] when it ends.
  final Set<Object> removing;

  const PagedState({
    this.items = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 0,
    this.error,
    this.removing = const {},
  });

  /// [error] is cleared unless given: a state that was copied is a state that moved on.
  PagedState<T> copyWith({
    List<T>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? error,
    Set<Object>? removing,
  }) => PagedState<T>(
    items: items ?? this.items,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    page: page ?? this.page,
    error: error,
    removing: removing ?? this.removing,
  );
}

/// One page of a [PagedNotifier]: its rows, and whether there may be another page after it.
typedef PageOf<T> = ({List<T> items, bool hasMore});

/// The paging every server-loaded list shares: a first page on creation, [loadMore] when the scroll
/// nears the end, [refresh] to reload the first page **in place** (the rows stay up until the new
/// ones land, so there is no skeleton flash), and a failure kept as [PagedState.error] without
/// throwing away what is already shown. A list only says what a page is ([loadPage]).
///
/// Held per scope and dropped when its screen closes (`NotifierProvider.autoDispose.family`), so
/// each opening starts from the first page.
///
/// **A row leaves in two steps**, so it can play its exit instead of vanishing: [beginRemoval] marks it
/// (it stays in the list, drawn leaving), and [finishRemoval] drops it when the exit has finished. A
/// refresh that lands in between keeps it until then, so the animation is never cut short by the
/// list reloading under it; [cancelRemoval] springs it back when what removed it failed.
abstract class PagedNotifier<T extends Object> extends Notifier<PagedState<T>> {
  bool _refreshing = false;

  /// Page [page] (from 0) of this list. May throw: the error is kept on the state.
  Future<PageOf<T>> loadPage(int page);

  /// What identifies a row across reloads (a transaction's id, a payment's id). By default the row itself.
  Object keyOf(T item) => item;

  @override
  PagedState<T> build() {
    Future.microtask(fetch);
    return PagedState<T>();
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null, page: 0, items: [], removing: {});
    await _load(0, replace: true);
  }

  /// Reloads everything loaded so far, **in place**: the rows stay up until the new ones land (no
  /// skeleton flash), and a list scrolled down through several pages keeps its pages instead of
  /// snapping back to the first one. A failure keeps what is shown.
  Future<void> refresh() async {
    if (state.isLoading || _refreshing) return;
    _refreshing = true;
    try {
      final through = state.page;
      final all = <T>[];
      var more = false;
      for (var p = 0; p <= through; p++) {
        final loaded = await loadPage(p);
        all.addAll(loaded.items);
        more = loaded.hasMore;
      }
      state = state.copyWith(items: _keepLeaving(all), hasMore: more, error: null);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    } finally {
      _refreshing = false;
    }
  }

  /// Marks the row with [key] as leaving. It stays in the list, drawn playing its exit.
  void beginRemoval(Object key) {
    if (state.removing.contains(key) || !state.items.any((i) => keyOf(i) == key)) return;
    state = state.copyWith(removing: {...state.removing, key}, error: state.error);
  }

  /// The row with [key] is staying after all (what removed it failed): it springs back.
  void cancelRemoval(Object key) {
    if (!state.removing.contains(key)) return;
    state = state.copyWith(removing: {...state.removing}..remove(key), error: state.error);
  }

  /// The exit of [key] has finished: drop the row.
  void finishRemoval(Object key) {
    state = state.copyWith(
      items: [for (final i in state.items) if (keyOf(i) != key) i],
      removing: {...state.removing}..remove(key),
      error: state.error,
    );
  }

  /// [fresh] with the rows that are mid-exit put back where they were, so a reload that no longer has
  /// them (the server already removed them) does not make them vanish before they have finished leaving.
  List<T> _keepLeaving(List<T> fresh) {
    if (state.removing.isEmpty) return fresh;
    final have = {for (final i in fresh) keyOf(i)};
    final merged = [...fresh];
    for (var at = 0; at < state.items.length; at++) {
      final item = state.items[at];
      final key = keyOf(item);
      if (state.removing.contains(key) && !have.contains(key)) merged.insert(at.clamp(0, merged.length), item);
    }
    return merged;
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    final next = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _load(next, replace: false);
  }

  Future<void> _load(int page, {required bool replace}) async {
    try {
      final loaded = await loadPage(page);
      state = state.copyWith(
        items: replace ? _keepLeaving(loaded.items) : [...state.items, ...loaded.items],
        isLoading: false,
        isLoadingMore: false,
        hasMore: loaded.hasMore,
        page: page,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, isLoadingMore: false, error: e.toString());
    }
  }
}
