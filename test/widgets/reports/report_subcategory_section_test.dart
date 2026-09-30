import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/date_range.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/providers/reports_provider.dart';
import 'package:nafia/widgets/fetch_error.dart';
import 'package:nafia/widgets/glass_card.dart';
import 'package:nafia/widgets/reports/report_breakdown_chart.dart';
import 'package:nafia/widgets/reports/report_subcategory_section.dart';
import 'package:nafia/widgets/skeleton_text.dart';

const _dining = ReportBucket(
  id: 'dining',
  name: 'Dining',
  color: '#B45309',
  amount: 900,
  percentage: 60,
  transactionCount: 9,
);

const _travel = ReportBucket(
  id: 'travel',
  name: 'Travel',
  color: '#0891B2',
  amount: 600,
  percentage: 40,
  transactionCount: 3,
);

ReportBreakdown _pieces({
  bool incomplete = false,
  List<ReportBucket>? buckets,
}) => ReportBreakdown(
  total: 900,
  currency: 'USD',
  hasData: true,
  incomplete: incomplete,
  buckets:
      buckets ??
      const [
        ReportBucket(
          id: 'restaurants',
          name: 'Restaurants',
          amount: 600,
          percentage: 66.7,
          transactionCount: 6,
        ),
        ReportBucket(
          id: 'fast_food',
          name: 'Fast food',
          amount: 240,
          percentage: 26.7,
          transactionCount: 2,
        ),
        ReportBucket(
          id: 'coffee',
          name: 'Coffee',
          amount: 60,
          percentage: 6.7,
          transactionCount: 1,
        ),
      ],
);

void main() {
  final query = ReportQuery(range: DateRange.month(DateTime(2026, 9)));

  Future<void> pump(
    WidgetTester tester, {
    required Future<ReportBreakdown> Function(ReportSliceKey key) load,
    ReportBucket? selected = _dining,
    String? selectedPieceId,
    ValueChanged<String?>? onPieceSelected,
    // Wide enough that no label wraps in the test environment's fallback font (about twice as
    // wide as the real one) — a wrapped label is a different layout question from these.
    double width = 800,
  }) {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      ProviderScope(
        // Riverpod 3 re-runs a failed provider on a backoff timer by default, which would keep
        // a failure in its loading state for the length of the test.
        retry: (_, _) => null,
        overrides: [
          reportSubcategoriesProvider.overrideWith((ref, key) => load(key)),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReportSubcategorySection(
                query: query,
                selected: selected,
                selectedPieceId: selectedPieceId,
                onPieceSelected: onPieceSelected,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lets the banner's entrance and the card's size animation finish — without
  /// `pumpAndSettle`, which never returns while a skeleton is pulsing.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('loaded', () {
    testWidgets(
      'lists each subcategory with its amount and its share of the slice',
      (tester) async {
        await pump(tester, load: (_) async => _pieces());
        await tester.pumpAndSettle();

        expect(find.text('Subcategories'), findsOneWidget);
        expect(find.text('Restaurants'), findsOneWidget);
        expect(find.text('Fast food'), findsOneWidget);
        expect(find.text('Coffee'), findsOneWidget);
        expect(find.text(r'$600.00'), findsOneWidget);
        expect(find.text(r'$240.00'), findsOneWidget);
        expect(find.text(r'$60.00'), findsOneWidget);
        // 66.7 / 26.7 / 6.7 — shares of the slice, rounded like the Summary's badge.
        expect(find.text('67%'), findsOneWidget);
        expect(find.text('27%'), findsOneWidget);
        expect(find.text('7%'), findsOneWidget);
      },
    );

    testWidgets(
      'asks for the slice that is selected, in the tab\'s own query',
      (tester) async {
        final keys = <ReportSliceKey>[];
        await pump(
          tester,
          load: (key) async {
            keys.add(key);
            return _pieces();
          },
        );
        await tester.pumpAndSettle();

        expect(keys, [(query: query, bucketId: 'dining')]);
      },
    );

    testWidgets('a dot beside each row is the colour of its piece on the pie', (
      tester,
    ) async {
      await pump(tester, load: (_) async => _pieces());
      await tester.pumpAndSettle();

      final shades = reportSubcategoryColors(reportBucketColor(_dining), 3);
      final dots = tester
          .widgetList<Container>(find.byKey(const ValueKey('subcategory-dot')))
          .toList();
      expect(dots, hasLength(3));
      for (var i = 0; i < 3; i++) {
        expect(
          (dots[i].decoration as BoxDecoration).color!.toARGB32(),
          shades[i].toARGB32(),
        );
      }
    });

    testWidgets(
      'a slice with a single subcategory still shows its one row, at 100%',
      (tester) async {
        await pump(
          tester,
          load: (_) async => _pieces(
            buckets: const [
              ReportBucket(
                id: 'groceries',
                name: 'Groceries',
                amount: 900,
                percentage: 100,
                transactionCount: 9,
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Groceries'), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
      },
    );

    testWidgets('a share under 1% reads "<1%", not an empty-looking 0%', (
      tester,
    ) async {
      await pump(
        tester,
        load: (_) async => _pieces(
          buckets: const [
            ReportBucket(
              id: 'a',
              name: 'Big',
              amount: 899.6,
              percentage: 99.96,
              transactionCount: 5,
            ),
            ReportBucket(
              id: 'b',
              name: 'Tiny',
              amount: 0.4,
              percentage: 0.04,
              transactionCount: 1,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('<1%'), findsOneWidget);
    });

    testWidgets(
      'a long name is ellipsised rather than pushing the amount off the row',
      (tester) async {
        await pump(
          tester,
          width: 320,
          load: (_) async => _pieces(
            buckets: const [
              ReportBucket(
                id: 'long',
                name:
                    'A subcategory name that is very much longer than any row could fit',
                amount: 900,
                percentage: 100,
                transactionCount: 9,
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text(r'$900.00'), findsOneWidget);
      },
    );
  });

  group('while it loads', () {
    testWidgets(
      'shows the title and skeleton rows — never a spinner, and not the figures',
      (tester) async {
        final completer = Completer<ReportBreakdown>();
        await pump(tester, load: (_) => completer.future);
        await settle(tester);

        expect(find.text('Subcategories'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        // A name and an amount per row, three rows.
        expect(find.byType(SkeletonText), findsNWidgets(6));
        expect(find.byKey(const ValueKey('subcategory-dot')), findsNothing);
      },
    );

    testWidgets(
      'the skeleton and the loaded card are the same height for the same number of rows — nothing jumps',
      (tester) async {
        final completer = Completer<ReportBreakdown>();
        await pump(tester, load: (_) => completer.future);
        await settle(tester);
        final loading = tester.getSize(find.byType(GlassCard));

        completer.complete(_pieces());
        await settle(tester);
        final loaded = tester.getSize(find.byType(GlassCard));

        expect(loaded.height, closeTo(loading.height, 0.01));
      },
    );

    testWidgets(
      'a different slice shows its own skeleton, not the last slice\'s pieces',
      (tester) async {
        final travel = Completer<ReportBreakdown>();
        await pump(
          tester,
          load: (key) => key.bucketId == 'dining'
              ? Future.value(_pieces())
              : travel.future,
        );
        await tester.pumpAndSettle();
        expect(find.text('Restaurants'), findsOneWidget);

        await pump(
          tester,
          selected: _travel,
          load: (key) => key.bucketId == 'dining'
              ? Future.value(_pieces())
              : travel.future,
        );
        await settle(tester);

        expect(find.text('Restaurants'), findsNothing);
        expect(find.byType(SkeletonText), findsNWidgets(6));
      },
    );
  });

  group('selecting a piece', () {
    Color? tintOf(WidgetTester tester, int row) =>
        (tester
                    .widgetList<DecoratedBox>(
                      find.byKey(const ValueKey('subcategory-row')),
                    )
                    .toList()[row]
                    .decoration
                as BoxDecoration)
            .color;

    testWidgets('tapping a row selects that piece', (tester) async {
      final picked = <String?>[];
      await pump(
        tester,
        load: (_) async => _pieces(),
        onPieceSelected: picked.add,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fast food'));

      expect(picked, ['fast_food']);
    });

    testWidgets(
      'tapping the selected row again clears it — back to the whole slice',
      (tester) async {
        final picked = <String?>[];
        await pump(
          tester,
          load: (_) async => _pieces(),
          selectedPieceId: 'fast_food',
          onPieceSelected: picked.add,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Fast food'));

        expect(picked, [null]);
      },
    );

    testWidgets(
      'the selected row is tinted in its piece\'s colour, and only that row',
      (tester) async {
        await pump(
          tester,
          load: (_) async => _pieces(),
          selectedPieceId: 'fast_food',
          onPieceSelected: (_) {},
        );
        await tester.pumpAndSettle();

        final shade = reportSubcategoryColors(reportBucketColor(_dining), 3)[1];
        expect(tintOf(tester, 0), Colors.transparent);
        expect(
          tintOf(tester, 1)!.toARGB32() & 0x00FFFFFF,
          shade.toARGB32() & 0x00FFFFFF,
        );
        expect(tintOf(tester, 1)!.a, greaterThan(0));
        expect(tintOf(tester, 2), Colors.transparent);
      },
    );

    testWidgets('nothing in a row is bold — selected or not', (tester) async {
      await pump(
        tester,
        load: (_) async => _pieces(),
        selectedPieceId: 'coffee',
        onPieceSelected: (_) {},
      );
      await tester.pumpAndSettle();

      // Selection is the tint (and the name's darker colour), not a heavier weight that would also
      // shift the text.
      for (final text in [
        'Coffee',
        'Fast food',
        r'$600.00',
        r'$60.00',
        '67%',
        '7%',
      ]) {
        final weight = tester.widget<Text>(find.text(text)).style!.fontWeight!;
        expect(
          weight.value,
          lessThanOrEqualTo(FontWeight.w500.value),
          reason: text,
        );
      }
    });

    testWidgets('every row is at least the 48dp touch floor tall', (
      tester,
    ) async {
      await pump(tester, load: (_) async => _pieces(), onPieceSelected: (_) {});
      await tester.pumpAndSettle();

      for (final row
          in tester
              .widgetList<DecoratedBox>(
                find.byKey(const ValueKey('subcategory-row')),
              )
              .indexed) {
        final size = tester.getSize(
          find.byKey(const ValueKey('subcategory-row')).at(row.$1),
        );
        expect(
          size.height + 6,
          greaterThanOrEqualTo(48),
        ); // + the 3px above and below
      }
    });

    testWidgets(
      'a blanked list (something could not be converted) can still be picked from',
      (tester) async {
        final picked = <String?>[];
        await pump(
          tester,
          load: (_) async => _pieces(incomplete: true),
          onPieceSelected: picked.add,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Coffee'));

        expect(picked, ['coffee']);
      },
    );

    testWidgets('a skeleton row is not a control', (tester) async {
      final picked = <String?>[];
      final never = Completer<ReportBreakdown>();
      await pump(
        tester,
        load: (_) => never.future,
        onPieceSelected: picked.add,
      );
      await settle(tester);

      await tester.tap(find.byType(InkWell).first);

      expect(picked, isEmpty);
    });
  });

  group('when the server could not convert everything', () {
    testWidgets(
      'blanks the amounts and drops the shares — a share of a short figure is wrong',
      (tester) async {
        await pump(tester, load: (_) async => _pieces(incomplete: true));
        await tester.pumpAndSettle();

        expect(find.text('Restaurants'), findsOneWidget); // names stay
        expect(find.text('—'), findsNWidgets(3));
        expect(find.text(r'$600.00'), findsNothing);
        expect(find.textContaining('%'), findsNothing);
      },
    );
  });

  group('when there is nothing to show', () {
    testWidgets(
      'a slice that came back empty draws no title over an empty card',
      (tester) async {
        await pump(
          tester,
          load: (_) async => const ReportBreakdown(
            total: 0,
            currency: 'USD',
            hasData: false,
            incomplete: false,
            buckets: [],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Subcategories'), findsNothing);
        expect(find.byType(GlassCard), findsNothing);
      },
    );

    testWidgets(
      'with no slice selected it is absent and asks the server nothing',
      (tester) async {
        var asked = 0;
        await pump(
          tester,
          selected: null,
          load: (_) async {
            asked++;
            return _pieces();
          },
        );
        await tester.pumpAndSettle();

        expect(find.text('Subcategories'), findsNothing);
        expect(asked, 0);
      },
    );
  });

  group('when the load fails', () {
    testWidgets('says so, with a Retry that asks again', (tester) async {
      var asked = 0;
      await pump(
        tester,
        load: (_) async {
          asked++;
          if (asked == 1) throw Exception('boom');
          return _pieces();
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(FetchErrorState), findsOneWidget);
      expect(find.text("Couldn't load the subcategories."), findsOneWidget);
      // The title stays: it is still the section the user asked for.
      expect(find.text('Subcategories'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(asked, 2);
      expect(find.byType(FetchErrorState), findsNothing);
      expect(find.text('Restaurants'), findsOneWidget);
    });
  });

  group('deselecting', () {
    testWidgets('takes the section away at once — no slide, fade or resize', (
      tester,
    ) async {
      await pump(tester, load: (_) async => _pieces());
      await tester.pumpAndSettle();
      expect(find.text('Restaurants'), findsOneWidget);

      await pump(tester, selected: null, load: (_) async => _pieces());
      await tester.pump(); // one frame, not an animation's worth

      expect(find.text('Restaurants'), findsNothing);
      expect(find.text('Subcategories'), findsNothing);
      expect(tester.getSize(find.byType(ReportSubcategorySection)).height, 0);
    });

    testWidgets('selecting again brings it straight back', (tester) async {
      await pump(tester, load: (_) async => _pieces());
      await tester.pumpAndSettle();
      await pump(tester, selected: null, load: (_) async => _pieces());
      await tester.pump();

      await pump(tester, load: (_) async => _pieces());
      await tester.pumpAndSettle();

      expect(find.text('Restaurants'), findsOneWidget);
      expect(
        tester.getSize(find.byType(ReportSubcategorySection)).height,
        greaterThan(0),
      );
    });

    testWidgets(
      'appears in one frame, skeleton first, without animating its size',
      (tester) async {
        final pending = Completer<ReportBreakdown>();
        await pump(tester, selected: null, load: (_) => pending.future);
        await tester.pump();

        await pump(tester, load: (_) => pending.future);
        await tester.pump();
        final first = tester
            .getSize(find.byType(ReportSubcategorySection))
            .height;
        await tester.pump(const Duration(milliseconds: 100));

        expect(first, greaterThan(0));
        expect(
          tester.getSize(find.byType(ReportSubcategorySection)).height,
          first,
        );
      },
    );

    testWidgets(
      'the skeleton\'s rows become real rows without the card resizing over time',
      (tester) async {
        final completer = Completer<ReportBreakdown>();
        await pump(tester, load: (_) => completer.future);
        await tester.pump();

        completer.complete(_pieces());
        await tester.pump();
        final atOnce = tester.getSize(find.byType(GlassCard)).height;
        await tester.pump(const Duration(milliseconds: 300));

        expect(tester.getSize(find.byType(GlassCard)).height, atOnce);
      },
    );
  });
}
