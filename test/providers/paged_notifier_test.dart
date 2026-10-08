import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/paged_notifier.dart';

/// A list whose pages are scripted: page n is `pages[n]`, and what it does is up to the test.
class _Scripted extends PagedNotifier<int> {
  final List<List<int>> pages;
  final int pageSize;
  final calls = <int>[];
  Completer<void>? gate;
  Object? failOn;
  _Scripted(this.pages, {this.pageSize = 2});

  @override
  Future<PageOf<int>> loadPage(int page) async {
    calls.add(page);
    if (gate != null) await gate!.future;
    if (failOn == page) throw Exception('offline');
    final rows = page < pages.length ? pages[page] : <int>[];
    return (items: rows, hasMore: rows.length >= pageSize);
  }
}

void main() {
  late ProviderContainer c;
  late _Scripted n;
  late NotifierProvider<_Scripted, PagedState<int>> p;

  Future<void> start(List<List<int>> pages) async {
    n = _Scripted(pages);
    p = NotifierProvider<_Scripted, PagedState<int>>(() => n);
    c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(p, (_, _) {});
    await pumpEventQueue();
  }

  PagedState<int> s() => c.read(p);

  test('opens loading, then holds the first page', () async {
    n = _Scripted([[1, 2], [3, 4]])..gate = Completer();
    p = NotifierProvider<_Scripted, PagedState<int>>(() => n);
    c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(p, (_, _) {});
    expect(s().isLoading, isTrue);
    expect(s().items, isEmpty);
    n.gate!.complete();
    await pumpEventQueue();
    expect(s().isLoading, isFalse);
    expect(s().items, [1, 2]);
    expect(s().hasMore, isTrue, reason: 'a full page means there may be another');
  });

  test('loadMore appends the next page, and stops when a page is short', () async {
    await start([[1, 2], [3, 4], [5]]);
    await n.loadMore();
    expect(s().items, [1, 2, 3, 4]);
    await n.loadMore();
    expect(s().items, [1, 2, 3, 4, 5]);
    expect(s().hasMore, isFalse);
    await n.loadMore();
    expect(n.calls, [0, 1, 2], reason: 'nothing is asked after the last page');
  });

  test('loadMore is ignored while one is already on its way', () async {
    await start([[1, 2], [3, 4], [5, 6]]);
    n.gate = Completer();
    final first = n.loadMore();
    await n.loadMore();
    expect(n.calls.where((x) => x == 1).length, 1);
    n.gate!.complete();
    await first;
    expect(s().items, [1, 2, 3, 4]);
  });

  test('refresh reloads the first page in place: the rows stay up, there is no loading state', () async {
    await start([[1, 2]]);
    n.gate = Completer();
    var sawLoading = false;
    c.listen(p, (_, next) => sawLoading = sawLoading || next.isLoading);
    final refreshing = n.refresh();
    expect(s().items, [1, 2], reason: 'still showing what it had');
    n.pages[0] = [9, 8];
    n.gate!.complete();
    await refreshing;
    expect(s().items, [9, 8]);
    expect(sawLoading, isFalse);
  });

  test('a second refresh while one is running does nothing', () async {
    await start([[1, 2]]);
    n.gate = Completer();
    final a = n.refresh();
    await n.refresh();
    n.gate!.complete();
    await a;
    expect(n.calls.length, 2, reason: 'the first load and one refresh');
  });

  test('a failure is kept as the error, and the rows already shown stay', () async {
    await start([[1, 2], [3, 4]]);
    n.failOn = 1;
    await n.loadMore();
    expect(s().error, contains('offline'));
    expect(s().items, [1, 2]);
    expect(s().isLoadingMore, isFalse);
    n.failOn = null;
    await n.loadMore();
    expect(s().error, isNull, reason: 'a page that comes through clears it');
    expect(s().items, [1, 2, 3, 4]);
  });

  test('a first page that fails leaves an empty list with the error', () async {
    n = _Scripted([[1]])..failOn = 0;
    p = NotifierProvider<_Scripted, PagedState<int>>(() => n);
    c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(p, (_, _) {});
    await pumpEventQueue();
    expect(s().isLoading, isFalse);
    expect(s().items, isEmpty);
    expect(s().error, isNotNull);
  });

  test('fetch starts over from the first page', () async {
    await start([[1, 2], [3, 4]]);
    await n.loadMore();
    await n.fetch();
    expect(s().items, [1, 2]);
    expect(s().page, 0);
  });

  group('a row leaving', () {
    test('is marked, stays in the list while it exits, and is dropped when the exit has finished', () async {
      await start([[1, 2, 3]]);
      n.beginRemoval(2);
      expect(s().removing, {2});
      expect(s().items, [1, 2, 3], reason: 'still there, drawn leaving');
      n.finishRemoval(2);
      expect(s().items, [1, 3]);
      expect(s().removing, isEmpty);
    });

    test('can be cancelled: what removed it failed, so it stays', () async {
      await start([[1, 2, 3]]);
      n.beginRemoval(2);
      n.cancelRemoval(2);
      expect(s().removing, isEmpty);
      expect(s().items, [1, 2, 3]);
    });

    test('a row that is not in the list cannot be marked, and marking twice is the same as once', () async {
      await start([[1, 2]]);
      n.beginRemoval(99);
      expect(s().removing, isEmpty);
      n.beginRemoval(1);
      n.beginRemoval(1);
      expect(s().removing, {1});
    });

    test('a reload that no longer has it does not cut its exit short', () async {
      await start([[1, 2, 3]]);
      n.beginRemoval(2);
      n.pages[0] = [1, 3]; // the server already removed it
      await n.refresh();
      expect(s().items, [1, 2, 3], reason: 'kept, where it was, until it has finished leaving');
      n.finishRemoval(2);
      expect(s().items, [1, 3]);
    });

    test('and once it has finished, a reload without it stays without it', () async {
      await start([[1, 2, 3]]);
      n.beginRemoval(2);
      n.finishRemoval(2);
      n.pages[0] = [1, 3];
      await n.refresh();
      expect(s().items, [1, 3]);
    });

    test('starting over drops every exit in flight', () async {
      await start([[1, 2]]);
      n.beginRemoval(1);
      await n.fetch();
      expect(s().removing, isEmpty);
    });

    test('an error is not lost by marking or dropping a row', () async {
      await start([[1, 2], [3, 4]]);
      n.failOn = 1;
      await n.loadMore();
      n.beginRemoval(1);
      expect(s().error, isNotNull);
      n.finishRemoval(1);
      expect(s().error, isNotNull);
    });
  });

  group('refresh', () {
    test('reloads every page loaded so far, so a list scrolled down keeps its pages', () async {
      await start([[1, 2], [3, 4], [5, 6]]);
      await n.loadMore();
      await n.loadMore();
      expect(s().items, [1, 2, 3, 4, 5, 6]);
      n.calls.clear();
      n.pages[1] = [30, 40];
      await n.refresh();
      expect(n.calls, [0, 1, 2]);
      expect(s().items, [1, 2, 30, 40, 5, 6]);
      expect(s().page, 2, reason: 'still where it was');
    });

    test('a failure keeps the rows and says so', () async {
      await start([[1, 2], [3, 4]]);
      await n.loadMore();
      n.failOn = 1;
      await n.refresh();
      expect(s().items, [1, 2, 3, 4]);
      expect(s().error, contains('offline'));
    });
  });
}
