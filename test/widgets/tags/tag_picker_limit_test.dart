import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/providers/tags_provider.dart';
import 'package:nafia/widgets/tags/tag_picker_sheet.dart';

const _tags = [
  Tag(id: 't1', name: 'alpha'),
  Tag(id: 't2', name: 'bravo'),
  Tag(id: 't3', name: 'charlie'),
  Tag(id: 't4', name: 'delta'),
  Tag(id: 't5', name: 'echo'),
  Tag(id: 't6', name: 'foxtrot'),
];

class _FixedTagsNotifier extends TagsNotifier {
  @override
  TagsState build() => const TagsState(tags: _tags);

  @override
  Future<void> fetch() async {}
}

Future<Set<String>?> _open(WidgetTester tester, {required Set<String> initial}) async {
  Set<String>? result;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tagsProvider.overrideWith(_FixedTagsNotifier.new)],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showTagPickerSheet(context, selected: initial);
                },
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
  return result;
}

void main() {
  setUp(() {
    // A tall surface so all six tag rows are laid out (the sheet is a ListView).
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1000, 3000);
    view.devicePixelRatio = 1.0;
  });
  tearDown(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('shows the current count against the limit', (tester) async {
    await _open(tester, initial: {'t1', 't2'});
    expect(find.text('2/5'), findsOneWidget);
  });

  testWidgets('at five selected, an unselected tag cannot be added', (tester) async {
    await _open(tester, initial: {'t1', 't2', 't3', 't4', 't5'});
    expect(find.text('5/5'), findsOneWidget);
    expect(
      find.textContaining('Up to 5 tags per transaction'),
      findsOneWidget,
    );

    await tester.tap(find.text('foxtrot'));
    await tester.pump();
    // Still 5 — the sixth was rejected.
    expect(find.text('5/5'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  });

  testWidgets('a selected tag can still be removed while at the limit', (tester) async {
    Set<String>? result;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tagsProvider.overrideWith(_FixedTagsNotifier.new)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showTagPickerSheet(
                      context,
                      selected: const {'t1', 't2', 't3', 't4', 't5'},
                    );
                  },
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

    await tester.tap(find.text('echo')); // t5, currently selected
    await tester.pump();
    expect(find.text('4/5'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, {'t1', 't2', 't3', 't4'});
  });
}
