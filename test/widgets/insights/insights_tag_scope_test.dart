import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/insights_query.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/insights_filter_provider.dart';
import 'package:nafia/widgets/insights/snapshots_tab.dart';

class _FixedCategoriesNotifier extends CategoriesNotifier {
  _FixedCategoriesNotifier(this.fixed);
  final CategoriesState fixed;

  @override
  CategoriesState build() => fixed;

  @override
  Future<void> ensureLoaded() async {}
}

const _umrah = Tag(id: 'tag_umrah', name: 'Umrah', color: '#1D4ED8');
const _ramadan = Tag(id: 'tag_ramadan', name: 'Ramadan', color: '#C4962A');
const _tagPillKey = ValueKey('insightsTagFilterPill');

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  List<Tag> tags = const [_umrah, _ramadan],
  InsightsTagScope scope = InsightsTagScope.none,
  double textScale = 1.0,
  double width = 390,
}) async {
  late ProviderContainer container;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        categoriesConfigProvider.overrideWith(
          () => _FixedCategoriesNotifier(CategoriesState(tags: tags)),
        ),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          container = ProviderScope.containerOf(context);
          return MaterialApp(
            theme: NafiaTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                textScaler: TextScaler.linear(textScale),
                size: Size(width, 800),
              ),
              child: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: ScopeHeader(),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
  if (scope.isActive) {
    container.read(insightsTagScopeProvider.notifier).set(scope);
    await tester.pump();
  }
  return container;
}

void main() {
  testWidgets('with no tags there is no filter affordance at all', (tester) async {
    // Not a disabled button: a control whose only possible outcome is an empty
    // sheet is noise on a screen that is otherwise all numbers.
    await _pump(tester, tags: const []);

    expect(find.text('Tags'), findsNothing);
    expect(find.byIcon(Icons.sell_outlined), findsNothing);
  });

  testWidgets('unfiltered, the pill shows the label and no badge', (tester) async {
    await _pump(tester);

    expect(find.text('Tags'), findsOneWidget);
    expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
    expect(find.byIcon(Icons.sell_rounded), findsNothing);
    // No count badge, and no permanent block explaining a filter — there is
    // none active.
    expect(find.text('2'), findsNothing);
  });

  testWidgets(
      'an active scope keeps the "Tags" label and shows the count as a badge, '
      'not a text swap', (tester) async {
    await _pump(tester, scope: InsightsTagScope(['tag_umrah', 'tag_ramadan']));

    // The label never changes — this is the actual fix for the reported
    // jump, not an animation covering it up.
    expect(find.text('Tags'), findsOneWidget);
    expect(find.byIcon(Icons.sell_rounded), findsOneWidget);
    // The count rides a small badge instead.
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('there is no permanent chip row under the pills any more',
      (tester) async {
    // The old design drew every selected tag as a removable chip plus a
    // Clear button underneath — deliberately removed. The count on the pill
    // is the whole story now.
    await _pump(tester, scope: InsightsTagScope(['tag_umrah', 'tag_ramadan']));

    expect(find.text('Umrah'), findsNothing);
    expect(find.text('Ramadan'), findsNothing);
    expect(find.text('Clear'), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(find.textContaining('covers only'), findsNothing);
  });

  testWidgets('a long-press tooltip still names the selected tags', (tester) async {
    // Removing the always-on chip row shouldn't remove the information
    // entirely — it just shouldn't cost permanent screen space.
    await _pump(tester, scope: InsightsTagScope(['tag_umrah', 'tag_ramadan']));

    expect(find.byTooltip('Ramadan, Umrah'), findsOneWidget);
  });

  testWidgets('an inactive pill carries no tooltip', (tester) async {
    await _pump(tester);

    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets(
      'a tag the config cannot name still counts in the badge and is '
      'noted in the tooltip', (tester) async {
    // It is applied server-side either way, so the figures below really are
    // narrowed by it — the same reason TagDots draws a placeholder rather
    // than silently dropping an unresolved id.
    await _pump(tester, scope: InsightsTagScope(['tag_umrah', 'tag_gone']));

    expect(find.text('2'), findsOneWidget);
    expect(find.byTooltip('Umrah, +1 more'), findsOneWidget);
  });

  testWidgets(
      "the tag pill's own width never changes when a filter is toggled on",
      (tester) async {
    // This is the actual bug report: the pill used to grow/shrink jarringly
    // between "Tags" and a bare count with no animation. Now the label is
    // fixed and the badge is a non-layout-affecting overlay, so the box
    // should be pixel-identical whether or not a scope is active — not just
    // animated smoothly between two different sizes.
    final container = await _pump(tester);
    final inactiveWidth = tester.getSize(find.byKey(_tagPillKey)).width;
    final inactiveHeight = tester.getSize(find.byKey(_tagPillKey)).height;

    container
        .read(insightsTagScopeProvider.notifier)
        .set(InsightsTagScope(['tag_umrah', 'tag_ramadan']));
    await tester.pump();

    expect(tester.getSize(find.byKey(_tagPillKey)).width, inactiveWidth);
    expect(tester.getSize(find.byKey(_tagPillKey)).height, inactiveHeight);
  });

  testWidgets(
      'the month pill resizes through AnimatedSize rather than snapping',
      (tester) async {
    await _pump(tester);

    final animatedSize = tester.widget<AnimatedSize>(find.byType(AnimatedSize));
    expect(animatedSize.duration, greaterThan(Duration.zero));
    expect(animatedSize.curve, Curves.easeOutCubic);
  });

  testWidgets('the pills survive a narrow screen at a large text scale',
      (tester) async {
    // The month pill used to be alone on this row and could take whatever
    // width it liked. Sharing the line with the tag pill overflowed it — the
    // month label is Flexible + ellipsised for exactly this.
    tester.view.physicalSize = const Size(320 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await _pump(
      tester,
      tags: const [Tag(id: 'tag_long', name: 'Ramadan groceries 1447', color: '#C4962A')],
      scope: InsightsTagScope(['tag_long']),
      textScale: 1.6,
      width: 320,
    );

    expect(tester.takeException(), isNull);
  });
}
