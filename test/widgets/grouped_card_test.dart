import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/grouped_card.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('renders a divider between rows but not after the last one', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const GroupedCard(
          children: [
            SizedBox(key: Key('a'), height: 10),
            SizedBox(key: Key('b'), height: 10),
            SizedBox(key: Key('c'), height: 10),
          ],
        ),
      ),
    );

    expect(find.byType(Divider), findsNWidgets(2));
  });

  testWidgets('a single row gets no divider at all', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const GroupedCard(children: [SizedBox(key: Key('only'), height: 10)]),
      ),
    );

    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('GroupedActionRow shows title, subtitle, and trailing content', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        GroupedActionRow(
          icon: Icons.category_outlined,
          iconColor: Colors.blue,
          title: 'Category',
          subtitle: 'Where matches land',
          trailing: const Text('Dining'),
          onTap: () {},
        ),
      ),
    );

    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Where matches land'), findsOneWidget);
    expect(find.text('Dining'), findsOneWidget);
  });

  testWidgets('a null subtitle is simply omitted, not rendered blank', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        GroupedActionRow(
          icon: Icons.category_outlined,
          iconColor: Colors.blue,
          title: 'Category',
          trailing: const Text('Dining'),
        ),
      ),
    );

    expect(find.byType(Text), findsNWidgets(2)); // title + trailing only
  });

  testWidgets('tapping a row fires onTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        GroupedActionRow(
          icon: Icons.category_outlined,
          iconColor: Colors.blue,
          title: 'Category',
          trailing: const Text('Dining'),
          onTap: () => tapped = true,
        ),
      ),
    );

    await tester.tap(find.text('Category'));
    expect(tapped, isTrue);
  });
}
