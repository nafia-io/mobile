import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/widgets/tags/tag_chip.dart';

const _tag = Tag(id: 'ut_1', name: 'Umrah', color: '#1D4ED8');

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('renders the tag name', (tester) async {
    await _pump(tester, const TagChip(tag: _tag));
    expect(find.text('Umrah'), findsOneWidget);
  });

  testWidgets('shows no close button unless the row is editable', (
    tester,
  ) async {
    await _pump(tester, const TagChip(tag: _tag));
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('onRemove adds a close button that fires', (tester) async {
    var removed = false;
    await _pump(tester, TagChip(tag: _tag, onRemove: () => removed = true));

    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(removed, isTrue);
  });

  testWidgets('a tag with no color still renders', (tester) async {
    // The server allows a null color; falling back rather than throwing is the
    // same rule category icons follow for an unknown slug.
    await _pump(
      tester,
      const TagChip(
        tag: Tag(id: 'ut_2', name: 'Family'),
      ),
    );
    expect(find.text('Family'), findsOneWidget);
  });

  testWidgets('tapping the chip fires onTap', (tester) async {
    var tapped = false;
    await _pump(tester, TagChip(tag: _tag, onTap: () => tapped = true));
    await tester.tap(find.text('Umrah'));
    expect(tapped, isTrue);
  });
}
