import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/api_service.dart';
import 'package:nafia/widgets/home/home_widgets.dart';

// HomeCollapsingHeader's own rendering (given a t) is covered by
// home_collapsing_header_test.dart. What's specific to this file is the
// wiring: HomeHeaderSliverDelegate feeding a real
// SliverPersistentHeader(pinned: true, floating: true) inside a real
// NestedScrollView, with a real vsync/snapConfiguration — the combination
// that previously failed to even compile (FloatingHeaderSnapConfiguration
// isn't re-exported by material.dart, and its constructor isn't const).
class _Harness extends StatefulWidget {
  const _Harness();

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverPersistentHeader(
              pinned: true,
              floating: true,
              delegate: HomeHeaderSliverDelegate(
                topPadding: 0,
                netWorth: 1000,
                accountCount: 1,
                netWorthKnown: true,
                month: HomePeriodTotals(income: 3000, spent: 1200, sadaqah: 50),
                year: HomePeriodTotals(income: 24000, spent: 15000, sadaqah: 600),
                allTime: HomePeriodTotals(income: 90000, spent: 61000, sadaqah: 2400),
                monthLabel: 'September 2026',
                yearLabel: '2026',
                onPeriodShown: (_) {},
                onNotificationTap: () {},
                onProfileTap: () {},
                tickerProvider: this,
              ),
            ),
          ],
          body: ListView.builder(
            key: const Key('body-list'),
            itemCount: 60,
            itemBuilder: (_, i) => SizedBox(height: 60, child: Text('row $i')),
          ),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('builds without throwing', (tester) async {
    await tester.pumpWidget(const _Harness());
    expect(tester.takeException(), isNull);
    expect(find.text('row 0'), findsOneWidget);
  });

  testWidgets('dragging down collapses the header and eventually scrolls the body',
      (tester) async {
    await tester.pumpWidget(const _Harness());

    await tester.fling(find.byKey(const Key('body-list')), const Offset(0, -600), 800);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Enough scroll to have moved well past the header's own collapsible
    // range and into the body itself.
    expect(find.text('row 0'), findsNothing);
  });

  testWidgets('a drag that releases mid-collapse settles on its own via the snap animation',
      (tester) async {
    await tester.pumpWidget(const _Harness());

    // A short drag that doesn't fully collapse the header, released with no
    // fling velocity — the header must still resolve to a definite state on
    // its own (RenderSliverFloatingPersistentHeader's snap machinery), not
    // freeze wherever the finger let go.
    await tester.drag(find.byKey(const Key('body-list')), const Offset(0, -80));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling back up re-expands the header, no crash', (tester) async {
    await tester.pumpWidget(const _Harness());

    await tester.fling(find.byKey(const Key('body-list')), const Offset(0, -600), 800);
    await tester.pumpAndSettle();
    await tester.fling(find.byKey(const Key('body-list')), const Offset(0, 600), 800);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('row 0'), findsOneWidget);
  });
}
