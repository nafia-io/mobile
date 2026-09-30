import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/providers/rules_provider.dart';
import 'package:nafia/providers/tags_provider.dart';
import 'package:nafia/widgets/tags/tag_editor_sheet.dart';
import 'package:nafia/widgets/tags/tag_swatches.dart';

const _tag = Tag(id: 't1', name: 'Umrah', color: '#1D4ED8');

class _RecordingTagsNotifier extends TagsNotifier {
  String? deleted;
  ({String name, String? color})? created;

  @override
  TagsState build() => const TagsState(tags: [_tag]);
  @override
  Future<void> fetch() async {}
  @override
  Future<Tag> create({required String name, String? color}) async {
    created = (name: name, color: color);
    return Tag(id: 'new', name: name, color: color);
  }

  @override
  Future<void> delete(String id) async => deleted = id;
}

class _FixedRulesNotifier extends RulesNotifier {
  @override
  RulesState build() => const RulesState(rules: [], isLoading: false);
  @override
  Future<void> fetch() async {}
}

Future<_RecordingTagsNotifier> _open(WidgetTester tester, {Tag? tag}) async {
  final notifier = _RecordingTagsNotifier();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tagsProvider.overrideWith(() => notifier),
        rulesProvider.overrideWith(_FixedRulesNotifier.new),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showTagEditorSheet(context, tag: tag),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return notifier;
}

void main() {
  testWidgets('a new tag has no delete button', (tester) async {
    await _open(tester);
    expect(find.text('New tag'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Delete tag'), findsNothing);
  });

  testWidgets('a new tag defaults to a colour no existing tag is wearing', (
    tester,
  ) async {
    final notifier = await _open(tester);

    await tester.enterText(find.byType(TextField), 'Ramadan');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create tag'));
    await tester.pumpAndSettle();

    // The one existing tag is blue, the first swatch — not the default.
    expect(notifier.created?.color, kTagSwatches[1]);
  });

  testWidgets('a colour picked in the editor is the one that is saved', (
    tester,
  ) async {
    final notifier = await _open(tester);

    await tester.enterText(find.byType(TextField), 'Ramadan');
    await tester.tap(
      find.byWidgetPredicate((w) => w is TagSwatch && w.hex == '#DB2777'),
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create tag'));
    await tester.pumpAndSettle();

    expect(notifier.created?.color, '#DB2777');
  });

  testWidgets('editing keeps the tag on its own colour', (tester) async {
    await _open(tester, tag: _tag);

    // Blue is the tag's own colour, so blue is the selected swatch — the
    // smart default only applies to a tag that does not exist yet.
    expect(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is TagSwatch && w.hex == '#1D4ED8'),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'deleting an existing tag confirms it is irreversible, then deletes',
    (tester) async {
      final notifier = await _open(tester, tag: _tag);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Delete tag'));
      await tester.pumpAndSettle();

      expect(find.text('Delete "Umrah"?'), findsOneWidget);
      expect(
        find.textContaining('removed from every transaction'),
        findsOneWidget,
      );
      expect(find.textContaining("can’t be undone"), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(notifier.deleted, 't1');
    },
  );

  testWidgets('cancelling the confirmation leaves the tag alone', (
    tester,
  ) async {
    final notifier = await _open(tester, tag: _tag);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete tag'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(notifier.deleted, isNull);
  });
}
