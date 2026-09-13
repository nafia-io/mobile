import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/home/eased_pinned_sliver_header.dart';

// A minimal delegate: a fixed-color box whose height matches whatever the
// sliver hands it via shrinkOffset, with a Text reporting that shrinkOffset
// so tests can read back exactly what the delegate was built with.
class _TestDelegate extends SliverPersistentHeaderDelegate {
  const _TestDelegate({required this.max, required this.min});

  final double max;
  final double min;

  @override
  double get maxExtent => max;

  @override
  double get minExtent => min;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      key: const Key('header-box'),
      color: Colors.blue,
      alignment: Alignment.center,
      child: Text(
        'shrink:${shrinkOffset.toStringAsFixed(1)}',
        key: const Key('header-shrink-text'),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TestDelegate oldDelegate) =>
      max != oldDelegate.max || min != oldDelegate.min;
}

double _shrinkOffsetShown(WidgetTester tester) {
  final Text text = tester.widget(find.byKey(const Key('header-shrink-text')));
  final String data = text.data!;
  return double.parse(data.substring('shrink:'.length));
}

Widget _harness({
  required double max,
  required double min,
  required Curve curve,
}) {
  return MaterialApp(
    home: Scaffold(
      body: CustomScrollView(
        slivers: [
          EasedPinnedSliverHeader(
            delegate: _TestDelegate(max: max, min: min),
            curve: curve,
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => SizedBox(height: 100, child: Text('row $i')),
              childCount: 30,
            ),
          ),
        ],
      ),
    ),
  );
}

void main() {
  const max = 300.0;
  const min = 60.0;
  const range = max - min;

  testWidgets('at rest, the header is fully expanded and unshrunk', (tester) async {
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.easeInOutCubic));

    expect(_shrinkOffsetShown(tester), 0.0);
    expect(tester.getSize(find.byKey(const Key('header-box'))).height, max);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a small drag moves the eased header noticeably less than a linear one would',
      (tester) async {
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.easeInOutCubic));

    // Drag by 30% of the collapsible range.
    final double dragAmount = range * 0.3;
    await tester.drag(find.byType(CustomScrollView), Offset(0, -dragAmount));
    await tester.pump();

    final double shownShrink = _shrinkOffsetShown(tester);
    // A linear header would show shrink == dragAmount exactly. easeInOutCubic
    // is well below the diagonal in its first 30%, so the eased header must
    // have shrunk by strictly less than the raw drag distance — this is the
    // whole point of the curve, and the case that regresses to "feels just as
    // abrupt as before" if the easing silently stops being applied.
    expect(shownShrink, lessThan(dragAmount));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging exactly the full range fully collapses to minExtent',
      (tester) async {
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.easeInOutCubic));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -range));
    await tester.pump();

    expect(_shrinkOffsetShown(tester), closeTo(range, 0.5));
    expect(tester.getSize(find.byKey(const Key('header-box'))).height, closeTo(min, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging well past the full range stays clamped at minExtent, no overflow',
      (tester) async {
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.easeInOutCubic));

    await tester.drag(find.byType(CustomScrollView), Offset(0, -(range * 3)));
    await tester.pump();

    expect(_shrinkOffsetShown(tester), closeTo(range, 0.5));
    expect(tester.getSize(find.byKey(const Key('header-box'))).height, closeTo(min, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling back up fully re-expands the header, no residual gap',
      (tester) async {
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.easeInOutCubic));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -range));
    await tester.pump();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, range));
    await tester.pump();

    expect(_shrinkOffsetShown(tester), closeTo(0.0, 0.5));
    expect(tester.getSize(find.byKey(const Key('header-box'))).height, closeTo(max, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a linear curve reproduces the exact standard pinned-header behavior',
      (tester) async {
    // Curves.linear should behave identically to today's plain
    // SliverPersistentHeader(pinned: true) — this pins down that the easing
    // machinery, when the curve itself does nothing, changes nothing.
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.linear));

    final double dragAmount = range * 0.4;
    await tester.drag(find.byType(CustomScrollView), Offset(0, -dragAmount));
    await tester.pump();

    expect(_shrinkOffsetShown(tester), closeTo(dragAmount, 0.5));
    expect(tester.getSize(find.byKey(const Key('header-box'))).height, closeTo(max - dragAmount, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full drag-collapse-then-expand cycle across several steps never throws',
      (tester) async {
    await tester.pumpWidget(_harness(max: max, min: min, curve: Curves.easeInOutCubic));

    for (var i = 0; i < 10; i++) {
      await tester.drag(find.byType(CustomScrollView), Offset(0, -range / 10));
      await tester.pump();
    }
    expect(tester.takeException(), isNull);

    for (var i = 0; i < 10; i++) {
      await tester.drag(find.byType(CustomScrollView), Offset(0, range / 10));
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
  });
}
