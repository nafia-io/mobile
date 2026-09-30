import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/paginated_sliver_list.dart';

Widget _host(
  List<String> items, {
  bool loading = false,
  bool error = false,
  int pageSize = 20,
  int loadAhead = 3,
  Key? listKey,
}) {
  return MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: CustomScrollView(
        slivers: [
          PaginatedSliverList<String>(
            key: listKey,
            items: items,
            isInitialLoading: loading,
            hasError: error,
            pageSize: pageSize,
            loadAheadRows: loadAhead,
            initialSkeletonCount: 3,
            revealDelay: Duration.zero,
            itemBuilder: (_, item, __) =>
                SizedBox(height: 100, child: Center(child: Text(item))),
            skeletonBuilder: (_) =>
                const SizedBox(height: 100, child: Center(child: Text('skel'))),
            emptyBuilder: (_) => const Text('nothing here'),
            errorBuilder: (_) => const Text('load failed'),
          ),
        ],
      ),
    ),
  );
}

List<String> _make(int n) => List.generate(n, (i) => 'item $i');

/// The number of rows the list is currently willing to build (the revealed
/// window, plus any trailing loading skeletons) — deterministic regardless of
/// viewport height or cache extent.
int _revealedCount(WidgetTester tester) => tester
    .widget<SliverList>(find.byType(SliverList))
    .delegate
    .estimatedChildCount!;

void main() {
  testWidgets('first load renders the skeleton block, not items or empty', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const [], loading: true));
    expect(find.text('skel'), findsNWidgets(3));
    expect(find.text('nothing here'), findsNothing);
  });

  testWidgets('empty list renders the empty builder', (tester) async {
    await tester.pumpWidget(_host(const []));
    expect(find.text('nothing here'), findsOneWidget);
    expect(find.byType(SliverList), findsNothing);
  });

  testWidgets('error with no items renders the error builder', (tester) async {
    await tester.pumpWidget(_host(const [], error: true));
    expect(find.text('load failed'), findsOneWidget);
    expect(find.text('nothing here'), findsNothing);
  });

  testWidgets('reveals one page at a time, never the whole list', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_make(60), pageSize: 20, loadAhead: 3));
    // Only the first page is buildable; the other 40 rows aren't in the tree.
    expect(_revealedCount(tester), 20);
    expect(find.text('item 0'), findsOneWidget);

    // Sitting still doesn't pull more in.
    await tester.pump(const Duration(milliseconds: 20));
    expect(_revealedCount(tester), 20);
  });

  testWidgets('scrolling within loadAhead of the end reveals the next page', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_make(60), pageSize: 20, loadAhead: 3));
    expect(_revealedCount(tester), 20);

    // Far enough that a row inside the trigger zone (index >= 17) gets built.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1800));
    await tester.pump(); // schedule the post-frame reveal
    await tester.pump(const Duration(milliseconds: 1)); // apply it

    expect(_revealedCount(tester), 40);
  });

  testWidgets('an in-place shrink clamps the window, it does not reset it', (
    tester,
  ) async {
    const key = ValueKey('list');
    await tester.pumpWidget(_host(_make(60), listKey: key));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1800));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(_revealedCount(tester), 40);

    // 60 -> 25 rows (e.g. an optimistic delete / a filter change on the same
    // tab). The window clamps down to what's left, not back to page 1 (20).
    await tester.pumpWidget(_host(_make(25), listKey: key));
    await tester.pump();
    expect(_revealedCount(tester), 25);
  });

  testWidgets('a changed key resets the window to the first page', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_make(60), listKey: const ValueKey('a')));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1800));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(_revealedCount(tester), 40);

    // Back to the top, then swap to a different context (e.g. the other Amana
    // sub-tab) — the reveal window starts fresh at one page.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1800));
    await tester.pump();
    await tester.pumpWidget(_host(_make(60), listKey: const ValueKey('b')));
    await tester.pump();
    expect(_revealedCount(tester), 20);
  });
}
