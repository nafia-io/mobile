import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/providers/tags_provider.dart';
import 'package:nafia/screens/tags_screen.dart';
import 'package:nafia/widgets/floating_add_button.dart';

const _tags = [
  Tag(id: 't1', name: 'Umrah', color: '#1D4ED8'),
  Tag(id: 't2', name: 'Family'),
];

class _FixedTagsNotifier extends TagsNotifier {
  @override
  TagsState build() => const TagsState(tags: _tags);
  @override
  Future<void> fetch() async {}
}

Widget _screen() => ProviderScope(
  overrides: [tagsProvider.overrideWith(_FixedTagsNotifier.new)],
  child: MaterialApp(theme: NafiaTheme.light, home: const TagsScreen()),
);

void main() {
  testWidgets('lists the user\'s tags and offers an add affordance', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    expect(find.text('Umrah'), findsOneWidget);
    expect(find.text('Family'), findsOneWidget);
    expect(find.byType(FloatingAddButton), findsOneWidget);
  });

  testWidgets('tapping a tag opens the editor with a visible delete action', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    await tester.tap(find.text('Umrah'));
    await tester.pumpAndSettle();

    expect(find.text('Edit tag'), findsOneWidget);
    // The delete affordance is right there, not hidden behind a swipe.
    expect(find.widgetWithText(OutlinedButton, 'Delete tag'), findsOneWidget);
  });
}
