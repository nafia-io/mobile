import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/widgets/reports/report_legend.dart';

List<ReportBucket> _buckets(int n) => [
  for (var i = 0; i < n; i++)
    ReportBucket(
      id: 'c$i',
      name: 'Category number $i',
      amount: 100.0 - i,
      percentage: 10,
      transactionCount: 1,
    ),
];

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required List<ReportBucket> buckets,
    String? selectedId,
    ValueChanged<String?>? onChanged,
    double width = 320,
  }) {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: ReportLegend(
              buckets: buckets,
              selectedId: selectedId,
              onSelectionChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('is one line tall however many slices there are', (tester) async {
    await pump(tester, buckets: _buckets(2));
    final two = tester.getSize(find.byType(ReportLegend));

    await pump(tester, buckets: _buckets(13));
    final thirteen = tester.getSize(find.byType(ReportLegend));

    expect(two.height, ReportLegend.height);
    expect(thirteen.height, ReportLegend.height);
  });

  testWidgets('has a chip per slice, in the pie\'s order', (tester) async {
    await pump(tester, buckets: _buckets(4));

    final xs = [
      for (var i = 0; i < 4; i++)
        tester.getTopLeft(find.text('Category number $i')).dx,
    ];
    expect(xs, [...xs]..sort());
    expect(find.text('Category number 3'), findsOneWidget);
  });

  // The server's synthetic tail is `id: "other"`, and so is the resolver's own fallback
  // category, so a breakdown whose top slices include that category *and* have a tail folded
  // away carries two buckets with the same id. The legend keys each chip by bucket id to scroll
  // the selected one into view, so both chips got one GlobalKey: "Multiple widgets used the
  // same GlobalKey".
  testWidgets(
    'two slices sharing an id (a real "other" and the folded tail) do not clash',
    (tester) async {
      const buckets = [
        ReportBucket(
          id: 'food',
          name: 'Food',
          amount: 90,
          percentage: 40,
          transactionCount: 3,
        ),
        ReportBucket(
          id: 'other',
          name: 'Other',
          amount: 70,
          percentage: 30,
          transactionCount: 2,
        ),
        ReportBucket(
          id: 'other',
          name: 'Other',
          amount: 60,
          percentage: 30,
          transactionCount: 4,
        ),
      ];

      await pump(tester, buckets: buckets);

      expect(tester.takeException(), isNull);
      expect(find.text('Other'), findsNWidgets(2));
    },
  );

  testWidgets('tapping a chip selects it; tapping the selected one clears', (
    tester,
  ) async {
    final events = <String?>[];
    await pump(tester, buckets: _buckets(3), onChanged: events.add);

    await tester.tap(find.text('Category number 1'));
    expect(events, ['c1']);

    await pump(
      tester,
      buckets: _buckets(3),
      selectedId: 'c1',
      onChanged: events.add,
    );
    await tester.pumpAndSettle(); // the selected chip scrolls into view first
    await tester.tap(find.text('Category number 1'));
    expect(events, ['c1', null]);
  });

  testWidgets(
    'the chip is tappable across the whole strip height, not just the small pill',
    (tester) async {
      final events = <String?>[];
      await pump(tester, buckets: _buckets(3), onChanged: events.add);
      final chip = tester.getRect(find.text('Category number 0'));

      // Well below the 30px pill, still inside the 44px strip.
      await tester.tapAt(Offset(chip.center.dx, chip.center.dy + 18));

      expect(events, ['c0']);
    },
  );

  testWidgets('a slice selected elsewhere is scrolled into view', (
    tester,
  ) async {
    await pump(tester, buckets: _buckets(13));
    // Far off to the right of a 320px screen.
    expect(
      tester.getRect(find.text('Category number 12')).left,
      greaterThan(320),
    );

    await pump(tester, buckets: _buckets(13), selectedId: 'c12');
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.text('Category number 12'));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320));
  });

  testWidgets('a long name is ellipsised rather than stretching the chip', (
    tester,
  ) async {
    await pump(
      tester,
      buckets: [
        const ReportBucket(
          id: 'x',
          name:
              'An extraordinarily long category name that would run on forever',
          amount: 1,
          percentage: 1,
          transactionCount: 1,
        ),
      ],
    );

    expect(
      tester.getSize(find.textContaining('An extraordinarily')).width,
      lessThanOrEqualTo(140),
    );
    expect(tester.takeException(), isNull);
  });

  group('search', () {
    Finder labelled(String label) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == label,
    );
    final searchButton = labelled('Search');
    final field = find.byType(TextField);

    Widget host(
      List<ReportBucket> buckets, {
      String? selectedId,
      ValueChanged<String?>? onChanged,
    }) => MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: Center(
          child: ReportLegend(
            buckets: buckets,
            selectedId: selectedId,
            onSelectionChanged: onChanged ?? (_) {},
          ),
        ),
      ),
    );

    Future<void> settle(
      WidgetTester tester,
      List<ReportBucket> buckets, {
      String? selectedId,
      ValueChanged<String?>? onChanged,
    }) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        host(buckets, selectedId: selectedId, onChanged: onChanged),
      );
      await tester.pumpAndSettle();
    }

    List<ReportBucket> named(List<String> names) => [
      for (var i = 0; i < names.length; i++)
        ReportBucket(
          id: 'n$i',
          name: names[i],
          amount: 10,
          percentage: 10,
          transactionCount: 1,
        ),
    ];

    // Twelve chips — far more than a 320px strip holds.
    final many = named([
      'Groceries',
      'Dining',
      'Transport',
      'Loans',
      'Haram',
      'Rent',
      'Utilities',
      'Travel',
      'Charity',
      'Health',
      'Education',
      'Shopping',
    ]);

    testWidgets(
      'is absent while every chip fits — there is nothing to search through',
      (tester) async {
        await settle(tester, named(['Rent', 'Loans']));

        expect(searchButton, findsNothing);
        expect(field, findsNothing);
      },
    );

    testWidgets(
      'appears once the chips overflow, without changing the strip height',
      (tester) async {
        await settle(tester, many);

        expect(searchButton, findsOneWidget);
        expect(
          tester.getSize(find.byType(ReportLegend)).height,
          ReportLegend.height,
        );
      },
    );

    testWidgets('is pinned: it stays put while the chips scroll', (
      tester,
    ) async {
      await settle(tester, many);
      final before = tester.getTopLeft(searchButton);

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(searchButton), before);
    });

    testWidgets('tapping it opens a field and focuses it', (tester) async {
      await settle(tester, many);

      await tester.tap(searchButton);
      await tester.pumpAndSettle();

      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    });

    testWidgets(
      'the field draws no border or fill of its own — the pill is its only chrome',
      (tester) async {
        await settle(tester, many);
        await tester.tap(searchButton);
        await tester.pumpAndSettle();

        // What the theme resolves it to while focused, not what the widget asked for.
        final decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        expect(decoration.filled, isFalse);
        for (final border in [
          decoration.border,
          decoration.enabledBorder,
          decoration.focusedBorder,
          decoration.errorBorder,
          decoration.focusedErrorBorder,
          decoration.disabledBorder,
        ]) {
          expect(border, InputBorder.none);
        }
      },
    );

    testWidgets('sits one chip-gap from the first chip — closed and open', (
      tester,
    ) async {
      await settle(tester, many);
      Rect chip(String name) => tester.getRect(
        find
            .ancestor(
              of: find.text(name),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final gapBetweenChips = chip('Dining').left - chip('Groceries').right;
      expect(gapBetweenChips, 8);

      // The pill is the icon plus its 1px border and 6px inset on the left; 30px wide closed.
      final closedRight =
          tester.getTopLeft(find.byIcon(Icons.search_rounded)).dx - 7 + 30;
      expect(chip('Groceries').left - closedRight, gapBetweenChips);

      await tester.tap(searchButton);
      await tester.pumpAndSettle();
      // Open, the pill ends 20px past the centre of its × (a 40px-wide target, centred on it).
      final openRight =
          tester.getCenter(find.byIcon(Icons.close_rounded)).dx + 20;
      expect(chip('Groceries').left - openRight, gapBetweenChips);
    });

    testWidgets(
      'filters the chips as you type, immediately and case-insensitively',
      (tester) async {
        await settle(tester, many);
        await tester.tap(searchButton);
        await tester.pumpAndSettle();

        // One frame after typing — no debounce, no animation to wait out.
        await tester.enterText(field, 'DIN');
        await tester.pump();

        expect(find.text('Dining'), findsOneWidget);
        expect(find.text('Groceries'), findsNothing);
        expect(find.text('Rent'), findsNothing);
      },
    );

    testWidgets('keeps the pie\'s order among the matches', (tester) async {
      await settle(tester, many);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();

      await tester.enterText(
        field,
        'r',
      ); // Groceries, Transport, Rent, Charity, Travel …
      await tester.pump();

      final order = ['Groceries', 'Transport', 'Rent', 'Travel', 'Charity'];
      final xs = [for (final n in order) tester.getTopLeft(find.text(n)).dx];
      expect(xs, [...xs]..sort());
    });

    testWidgets(
      'a match reads the same as before — filtering does not restyle a chip',
      (tester) async {
        await settle(tester, many);
        final before = tester.getSize(find.text('Dining'));

        await tester.tap(searchButton);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'din');
        await tester.pump();

        expect(tester.getSize(find.text('Dining')), before);
      },
    );

    testWidgets(
      'the button stays while the filter leaves few chips — it does not vanish mid-typing',
      (tester) async {
        await settle(tester, many);
        await tester.tap(searchButton);
        await tester.pumpAndSettle();

        await tester.enterText(
          field,
          'dining',
        ); // one chip: fits with room to spare
        await tester.pumpAndSettle();

        expect(field, findsOneWidget);
        expect(labelled('Close search'), findsOneWidget);
      },
    );

    testWidgets('says so when nothing matches', (tester) async {
      await settle(tester, many);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();

      await tester.enterText(field, 'zzz');
      await tester.pump();

      expect(find.text('Nothing matches "zzz"'), findsOneWidget);
      expect(find.text('Dining'), findsNothing);
    });

    testWidgets('× restores every chip and puts the button back', (
      tester,
    ) async {
      await settle(tester, many);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'zzz');
      await tester.pump();

      await tester.tap(labelled('Close search'));
      await tester.pumpAndSettle();

      expect(field, findsNothing);
      expect(searchButton, findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.textContaining('Nothing matches'), findsNothing);
    });

    testWidgets(
      'opening it and leaving with nothing typed collapses it again',
      (tester) async {
        await settle(tester, many);
        await tester.tap(searchButton);
        await tester.pumpAndSettle();

        tester.widget<TextField>(field).focusNode!.unfocus();
        await tester.pumpAndSettle();

        expect(field, findsNothing);
        expect(searchButton, findsOneWidget);
      },
    );

    testWidgets('leaving it with something typed keeps the filter', (
      tester,
    ) async {
      await settle(tester, many);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'din');
      await tester.pump();

      tester.widget<TextField>(field).focusNode!.unfocus();
      await tester.pumpAndSettle();

      expect(field, findsOneWidget);
      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Rent'), findsNothing);
    });

    testWidgets(
      'tapping a chip while searching selects it and puts the keyboard away',
      (tester) async {
        final events = <String?>[];
        await settle(tester, many, onChanged: events.add);
        await tester.tap(searchButton);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'din');
        await tester.pump();

        await tester.tap(find.text('Dining'));
        await tester.pump();

        expect(events, ['n1']);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
      },
    );

    testWidgets(
      'a slice picked on the pie that the filter hides ends the search and is shown',
      (tester) async {
        await settle(tester, many);
        await tester.tap(searchButton);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'din');
        await tester.pump();

        // "Shopping" (the last chip) does not match "din".
        await tester.pumpWidget(host(many, selectedId: 'n11'));
        await tester.pumpAndSettle();

        expect(field, findsNothing);
        final rect = tester.getRect(find.text('Shopping'));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
      },
    );

    testWidgets('a new set of slices starts a fresh search', (tester) async {
      await settle(tester, many);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'din');
      await tester.pump();

      final other = [
        for (var i = 0; i < 12; i++)
          ReportBucket(
            id: 'm$i',
            name: 'Merchant $i',
            amount: 10,
            percentage: 10,
            transactionCount: 1,
          ),
      ];
      await tester.pumpWidget(host(other));
      await tester.pumpAndSettle();

      expect(field, findsNothing);
      expect(find.text('Merchant 0'), findsOneWidget);
    });

    testWidgets('is one accessible button, named for what it searches', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Center(
              child: ReportLegend(
                buckets: many,
                selectedId: null,
                onSelectionChanged: (_) {},
                searchLabel: 'Search merchants',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(labelled('Search merchants'), findsOneWidget);
    });
  });

  group('the skeleton', () {
    testWidgets(
      'is exactly the legend\'s height, so nothing beneath it moves',
      (tester) async {
        await pump(tester, buckets: _buckets(3));
        final legend = tester.getSize(find.byType(ReportLegend)).height;

        tester.view.physicalSize = const Size(320, 600);
        await tester.pumpWidget(
          MaterialApp(
            theme: NafiaTheme.light,
            home: const Scaffold(body: Center(child: ReportLegendSkeleton())),
          ),
        );

        expect(
          tester.getSize(find.byType(ReportLegendSkeleton)).height,
          legend,
        );
      },
    );

    testWidgets('clips on a narrow phone rather than overflowing', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(300, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: Center(child: ReportLegendSkeleton())),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
