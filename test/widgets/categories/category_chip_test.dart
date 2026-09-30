import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/widgets/categories/category_chip.dart';

const _groceries = Category(
  id: 'groceries',
  name: 'Groceries',
  icon: 'shopping_basket',
  color: '#65A30D',
);
const _charity = Category(
  id: 'charity',
  name: 'Charity',
  icon: 'volunteer_activism',
  color: '#C4962A',
  sadaqah: true,
);

Widget _wrap(Widget child, {required ThemeData theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('renders the category name in light mode', (tester) async {
    await tester.pumpWidget(
      _wrap(const CategoryChip(category: _groceries), theme: NafiaTheme.light),
    );

    expect(find.text('Groceries'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders without error in dark mode', (tester) async {
    await tester.pumpWidget(
      _wrap(const CategoryChip(category: _groceries), theme: NafiaTheme.dark),
    );

    expect(find.text('Groceries'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a sadaqah dot only for a sadaqah-flagged category', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const CategoryChip(category: _charity), theme: NafiaTheme.light),
    );
    expect(find.byKey(const Key('sadaqah_dot')), findsOneWidget);

    await tester.pumpWidget(
      _wrap(const CategoryChip(category: _groceries), theme: NafiaTheme.light),
    );
    expect(find.byKey(const Key('sadaqah_dot')), findsNothing);
  });

  testWidgets('invokes onTap when tapped', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        CategoryChip(category: _groceries, onTap: () => tapped = true),
        theme: NafiaTheme.light,
      ),
    );

    await tester.tap(find.byType(CategoryChip));
    expect(tapped, isTrue);
  });

  testWidgets('renders a subtitle when provided', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CategoryChip(category: _groceries, subtitle: '£420 this month'),
        theme: NafiaTheme.light,
      ),
    );

    expect(find.text('£420 this month'), findsOneWidget);
  });

  testWidgets('flat mode has no outer border or rounded corners', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const CategoryChip(category: _groceries, flat: true),
        theme: NafiaTheme.light,
      ),
    );

    final decoration =
        tester
                .widget<Container>(
                  find.byKey(const Key('category_chip_container')),
                )
                .decoration
            as BoxDecoration;
    expect(decoration.border, isNull);
    expect(decoration.borderRadius, isNull);
  });

  testWidgets('flat mode with showDivider draws a bottom divider only', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const CategoryChip(category: _groceries, flat: true, showDivider: true),
        theme: NafiaTheme.light,
      ),
    );

    final decoration =
        tester
                .widget<Container>(
                  find.byKey(const Key('category_chip_container')),
                )
                .decoration
            as BoxDecoration;
    final border = decoration.border as Border;
    expect(border.bottom.width, greaterThan(0));
    expect(border.top, BorderSide.none);
  });

  testWidgets('non-flat mode keeps the standalone bordered chip look', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const CategoryChip(category: _groceries), theme: NafiaTheme.light),
    );

    final decoration =
        tester
                .widget<Container>(
                  find.byKey(const Key('category_chip_container')),
                )
                .decoration
            as BoxDecoration;
    expect(decoration.border, isNotNull);
    expect(decoration.borderRadius, isNotNull);
  });
}
