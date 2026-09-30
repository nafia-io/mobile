import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/providers/tags_provider.dart';
import 'package:nafia/widgets/keyboard_safe_sheet_height.dart';
import 'package:nafia/widgets/tags/tag_picker_sheet.dart';
import 'package:nafia/widgets/tags/tag_swatches.dart';
import 'package:nafia/widgets/top_toast.dart';

/// A dismissed toast stays mounted (mid exit-animation) for
/// [kTopToastExitDuration] before its Timer actually clears, and
/// `showTopToast`'s overlay/entry state is a **module-level singleton**
/// shared by every test in this file (they run in one isolate) — so a toast
/// left mid-flight at the end of one test both trips flutter_test's
/// "no pending timers" invariant and leaves a stale `_overlayEntry` pointing
/// at a disposed tree, silently swallowing the next test's toast. See
/// `test/widgets/top_toast_test.dart` for the reference pattern this mirrors.
final _settleExit = kTopToastExitDuration + const Duration(milliseconds: 20);

const _tags = [
  Tag(id: 't1', name: 'alpha'),
  Tag(id: 't2', name: 'bravo'),
  Tag(id: 't3', name: 'charlie'),
  Tag(id: 't4', name: 'delta'),
  Tag(id: 't5', name: 'echo'),
  Tag(id: 't6', name: 'foxtrot'),
];

/// Every colour `create` was called with, in order (null = none sent).
final _createdColors = <String?>[];

class _FixedTagsNotifier extends TagsNotifier {
  @override
  TagsState build() => const TagsState(tags: _tags);

  @override
  Future<void> fetch() async {}

  @override
  Future<Tag> create({required String name, String? color}) async {
    _createdColors.add(color);
    final created = Tag(
      id: 't-created-${state.tags.length}',
      name: name,
      color: color,
    );
    state = state.copyWith(tags: [...state.tags, created]);
    return created;
  }
}

/// Records every call the picker makes to `onChanged`, in order, standing in
/// for whatever `_TagsRowState._saveTags` would actually do (the PUT + the
/// Wallet-list patch) — the picker itself has no idea what's on the other
/// side of that callback.
class _RecordingSave {
  final calls = <Set<String>>[];
  Object? throwOnNextCall;

  Future<void> call(Set<String> tagIds) async {
    calls.add(tagIds);
    final toThrow = throwOnNextCall;
    if (toThrow != null) {
      throwOnNextCall = null;
      throw toThrow;
    }
  }
}

Future<void> _open(
  WidgetTester tester, {
  required Set<String> initial,
  required Future<void> Function(Set<String>) onChanged,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [tagsProvider.overrideWith(_FixedTagsNotifier.new)],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showTagPickerSheet(
                  context,
                  selected: initial,
                  onChanged: onChanged,
                ),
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
}

/// Types [query] and waits out the Create prompt growing in. It arrives
/// through an `AnimatedSize`, so on the very next frame it is still clipped to
/// nothing and cannot be tapped — a person cannot tap it that quickly either.
Future<void> _typeQuery(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pump();
  await tester.pump(
    kSheetContentResizeDuration + const Duration(milliseconds: 20),
  );
}

Finder _swatch(String hex) =>
    find.byWidgetPredicate((w) => w is TagSwatch && w.hex == hex);

void main() {
  setUp(() {
    _createdColors.clear();
    // A tall surface so all six tag rows are laid out (the sheet is a ListView).
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1000, 3000);
    view.devicePixelRatio = 1.0;
  });
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('shows the current count against the limit', (tester) async {
    final save = _RecordingSave();
    await _open(tester, initial: {'t1', 't2'}, onChanged: save.call);
    expect(find.text('2/5'), findsOneWidget);
  });

  group('live saving — the whole point of this sheet', () {
    testWidgets('a toggle saves on its own, without pressing Done', (
      tester,
    ) async {
      final save = _RecordingSave();
      await _open(tester, initial: {'t1'}, onChanged: save.call);

      await tester.tap(find.text('bravo'));
      await tester.pump();
      await tester.pump(
        const Duration(milliseconds: 500),
      ); // past the save debounce

      expect(save.calls, [
        {'t1', 't2'},
      ]);
      // The sheet is still open — nothing here required Done.
      expect(find.text('Tags'), findsOneWidget);
    });

    testWidgets('a burst of toggles coalesces into one save, not one per tap', (
      tester,
    ) async {
      final save = _RecordingSave();
      await _open(tester, initial: const {}, onChanged: save.call);

      await tester.tap(find.text('alpha'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('bravo'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('charlie'));
      await tester.pump(const Duration(milliseconds: 500)); // now let it settle

      // Three taps, one network call — carrying the final selection.
      expect(save.calls, [
        {'t1', 't2', 't3'},
      ]);
    });

    testWidgets('closing via Done flushes a still-pending save immediately', (
      tester,
    ) async {
      final save = _RecordingSave();
      await _open(tester, initial: const {}, onChanged: save.call);

      await tester.tap(find.text('alpha'));
      await tester.pump(); // one frame — well inside the debounce window
      expect(save.calls, isEmpty, reason: 'debounce has not fired yet');

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(save.calls, [
        {'t1'},
      ]);
    });

    testWidgets('dismissing without Done still flushes a pending edit', (
      tester,
    ) async {
      final save = _RecordingSave();
      await _open(tester, initial: const {}, onChanged: save.call);

      await tester.tap(find.text('alpha'));
      await tester.pump();

      // Swipe the sheet away rather than tapping Done.
      await tester.drag(find.text('Tags'), const Offset(0, 800));
      await tester.pumpAndSettle();

      expect(save.calls, [
        {'t1'},
      ]);
    });

    testWidgets('a failed save reverts the selection count and shows a toast', (
      tester,
    ) async {
      final save = _RecordingSave()
        ..throwOnNextCall = Exception('network down');
      await _open(tester, initial: const {}, onChanged: save.call);

      await tester.tap(find.text('alpha'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.text('0/5'),
        findsOneWidget,
        reason: 'the failed toggle rolled back',
      );
      expect(find.text('Could not save tags.'), findsOneWidget);

      dismissTopToast();
      await tester.pump(_settleExit);
    });

    testWidgets('creating a new tag also saves live, without Done', (
      tester,
    ) async {
      final save = _RecordingSave();
      await _open(tester, initial: const {}, onChanged: save.call);

      await _typeQuery(tester, 'brand new');
      await tester.tap(find.textContaining('Create "brand new"'));
      await tester.pump(); // create() resolves via the fake TagsNotifier
      await tester.pump(const Duration(milliseconds: 500));

      expect(save.calls, isNotEmpty);
    });
  });

  group('choosing a colour while creating', () {
    testWidgets('the Create prompt offers the whole palette', (tester) async {
      await _open(tester, initial: const {}, onChanged: _RecordingSave().call);
      expect(find.byType(TagSwatch), findsNothing);

      await _typeQuery(tester, 'umrah');

      expect(find.byType(TagSwatch), findsNWidgets(kTagSwatches.length));
    });

    testWidgets('an untouched Create uses the least-used colour, not blue', (
      tester,
    ) async {
      await _open(tester, initial: const {}, onChanged: _RecordingSave().call);

      await _typeQuery(tester, 'umrah');
      await tester.tap(find.textContaining('Create "umrah"'));
      await tester.pump();

      // Every fixture tag is colourless, i.e. renders as brand blue, so blue
      // is the most-used colour and the default has to be some other one.
      expect(_createdColors, [kTagSwatches[1]]);
    });

    testWidgets('a picked colour is the one that gets sent', (tester) async {
      await _open(tester, initial: const {}, onChanged: _RecordingSave().call);

      await _typeQuery(tester, 'umrah');
      await tester.tap(_swatch('#DC2626'));
      await tester.pump();
      await tester.tap(find.textContaining('Create "umrah"'));
      await tester.pump();

      expect(_createdColors, ['#DC2626']);
    });

    testWidgets('the picked colour is shown as selected', (tester) async {
      await _open(tester, initial: const {}, onChanged: _RecordingSave().call);

      await _typeQuery(tester, 'umrah');
      await tester.tap(_swatch('#7C3AED'));
      await tester.pump();

      expect(
        find.descendant(
          of: _swatch('#7C3AED'),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets(
      'a chosen colour is not carried over — the next tag rotates on',
      (tester) async {
        await _open(
          tester,
          initial: const {},
          onChanged: _RecordingSave().call,
        );

        await _typeQuery(tester, 'first');
        await tester.tap(_swatch('#DC2626'));
        await tester.pump();
        await tester.tap(find.textContaining('Create "first"'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        await _typeQuery(tester, 'second');
        await tester.tap(find.textContaining('Create "second"'));
        await tester.pump();

        // Not red again: the pick applied to that one tag only. Red is now in
        // use, blue is used six times over, so the default is gold — unused
        // and first in palette order.
        expect(_createdColors, ['#DC2626', kTagSwatches[1]]);
      },
    );
  });

  group('at the limit', () {
    testWidgets(
      'an unselected row stays tappable but explains why nothing happened',
      (tester) async {
        final save = _RecordingSave();
        await _open(
          tester,
          initial: {'t1', 't2', 't3', 't4', 't5'},
          onChanged: save.call,
        );
        expect(find.text('5/5'), findsOneWidget);

        await tester.tap(find.text('foxtrot'));
        await tester.pump(); // toast text renders from its first frame

        // Still 5 — the sixth was rejected, and nothing was saved for it.
        expect(find.text('5/5'), findsOneWidget);
        expect(find.text('Remove a tag to add another.'), findsOneWidget);
        expect(save.calls, isEmpty);

        dismissTopToast();
        await tester.pump(_settleExit);
      },
    );

    testWidgets(
      'tapping Create at the limit explains why instead of creating',
      (tester) async {
        final save = _RecordingSave();
        await _open(
          tester,
          initial: {'t1', 't2', 't3', 't4', 't5'},
          onChanged: save.call,
        );

        await _typeQuery(tester, 'brand new tag');
        // The button itself isn't hidden or dead-looking...
        expect(find.textContaining('Create "brand new tag"'), findsOneWidget);

        await tester.tap(find.textContaining('Create "brand new tag"'));
        await tester.pump();

        // ...tapping it gives the same explanation a row tap does, and creates
        // nothing (still 5/5, no new tag row).
        expect(find.text('Remove a tag to add another.'), findsOneWidget);
        expect(find.text('5/5'), findsOneWidget);
        expect(save.calls, isEmpty);

        dismissTopToast();
        await tester.pump(_settleExit);
      },
    );

    testWidgets('a selected tag can still be removed while at the limit', (
      tester,
    ) async {
      final save = _RecordingSave();
      await _open(
        tester,
        initial: {'t1', 't2', 't3', 't4', 't5'},
        onChanged: save.call,
      );

      await tester.tap(find.text('echo')); // t5, currently selected
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('4/5'), findsOneWidget);
      expect(save.calls, [
        {'t1', 't2', 't3', 't4'},
      ]);
    });
  });

  group('empty search results', () {
    testWidgets(
      'a query that matches nothing sizes to the placeholder, not the full height cap',
      (tester) async {
        final save = _RecordingSave();
        await _open(tester, initial: const {}, onChanged: save.call);

        final heightWithResults = tester
            .getSize(find.byType(KeyboardSafeSheetHeight))
            .height;

        await _typeQuery(tester, 'zzz-no-match');

        expect(find.text('Nothing matches'), findsOneWidget);
        final heightWithEmptyState = tester
            .getSize(find.byType(KeyboardSafeSheetHeight))
            .height;

        // Regression guard: `Center` (the old placeholder wrapper) fills all
        // space a loose-but-bounded parent offers it, so this state used to
        // jump straight to the sheet's full 0.7 * 3000 = 2100 height cap
        // instead of sizing to its own short line of text — a fraction of
        // what six full tag rows need.
        //
        // The bound leaves room for the Create prompt, which a query that
        // matches nothing always shows and which now carries the colour
        // swatches — still a fraction of the cap.
        expect(heightWithEmptyState, lessThan(heightWithResults));
        expect(heightWithEmptyState, lessThan(450));
      },
    );
  });
}
