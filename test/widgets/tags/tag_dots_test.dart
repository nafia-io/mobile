import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/widgets/tags/tag_dots.dart';

/// The transaction list carries tag **ids**; colours come from the config
/// cache. Everything worth pinning here is about what happens when those two
/// disagree — which is the normal state of affairs on a cold start.
void main() {
  const umrah = Tag(
    id: 'ut_umrah',
    name: 'Umrah',
    color: '#C4962A',
    sortOrder: 0,
  );
  const family = Tag(
    id: 'ut_family',
    name: 'Family',
    color: '#1D4ED8',
    sortOrder: 1,
  );
  const bills = Tag(
    id: 'ut_bills',
    name: 'Bills',
    color: '#DC2626',
    sortOrder: 2,
  );
  const trip = Tag(id: 'ut_trip', name: 'Trip', color: '#059669', sortOrder: 3);

  Future<void> pump(
    WidgetTester tester, {
    required List<String> tagIds,
    required List<Tag> allTags,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: TagDots(tagIds: tagIds, allTags: allTags),
      ),
    ),
  );

  List<Color?> dotColors(WidgetTester tester) => tester
      .widgetList<Container>(find.byType(Container))
      .map((c) => (c.decoration as BoxDecoration?)?.color)
      .toList();

  testWidgets('draws one dot per tag in the tag list\'s own colour', (
    tester,
  ) async {
    await pump(
      tester,
      tagIds: ['ut_umrah', 'ut_family'],
      allTags: [umrah, family],
    );

    final colors = dotColors(tester);
    expect(colors, hasLength(2));
    expect(colors, contains(const Color(0xFFC4962A)));
    expect(colors, contains(const Color(0xFF1D4ED8)));
  });

  testWidgets('renders nothing at all when a transaction has no tags', (
    tester,
  ) async {
    await pump(tester, tagIds: const [], allTags: [umrah]);

    expect(find.byType(Container), findsNothing);
  });

  /// The sturdiness rule. A cold start, a failed config fetch, or a tag deleted
  /// after this page was fetched all land here — and all three want the same
  /// answer. Dropping the dot would make a tagged transaction look untagged,
  /// which the user has no way to notice is wrong.
  testWidgets(
    'an id the config cannot name still gets a dot, in a neutral colour',
    (tester) async {
      await pump(tester, tagIds: ['ut_ghost'], allTags: const []);

      final colors = dotColors(tester);
      expect(
        colors,
        hasLength(1),
        reason: 'the dot must survive, or the row reads as untagged',
      );
      expect(colors.single, isNot(const Color(0xFFC4962A)));
    },
  );

  testWidgets(
    'a partly-loaded config names what it can and neutralises the rest',
    (tester) async {
      await pump(tester, tagIds: ['ut_umrah', 'ut_ghost'], allTags: [umrah]);

      final colors = dotColors(tester);
      expect(colors, hasLength(2));
      expect(colors, contains(const Color(0xFFC4962A)));
    },
  );

  testWidgets('caps the dots and counts the remainder', (tester) async {
    await pump(
      tester,
      tagIds: ['ut_umrah', 'ut_family', 'ut_bills', 'ut_trip'],
      allTags: [umrah, family, bills, trip],
    );

    expect(dotColors(tester), hasLength(kMaxTagDots));
    expect(find.text('+1'), findsOneWidget);
  });

  testWidgets('no overflow pill when the tags fit exactly', (tester) async {
    await pump(
      tester,
      tagIds: ['ut_umrah', 'ut_family', 'ut_bills'],
      allTags: [umrah, family, bills],
    );

    expect(dotColors(tester), hasLength(3));
    expect(find.textContaining('+'), findsNothing);
  });

  /// Ordered by the config list, not by whatever order the ids arrived in, so
  /// a row's dots don't reshuffle between two fetches of the same data.
  testWidgets('dot order follows the tag list, not the id order', (
    tester,
  ) async {
    await pump(
      tester,
      tagIds: ['ut_family', 'ut_umrah'],
      allTags: [umrah, family],
    );

    expect(dotColors(tester), [
      const Color(0xFFC4962A),
      const Color(0xFF1D4ED8),
    ]);
  });

  testWidgets(
    'names the tags for a screen reader, which will never see a 9px circle',
    (tester) async {
      await pump(
        tester,
        tagIds: ['ut_umrah', 'ut_family'],
        allTags: [umrah, family],
      );

      expect(
        tester.getSemantics(find.byType(TagDots)).label,
        contains('Umrah'),
      );
    },
  );
}
