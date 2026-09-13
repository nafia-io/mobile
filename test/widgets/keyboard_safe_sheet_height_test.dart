import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/keyboard_safe_sheet_height.dart';

/// Pumps a tree with the given [MediaQueryData] and hands back whatever
/// [keyboardSafeSheetMaxHeight] computes for it.
Future<double> _computedMaxHeight(
  WidgetTester tester,
  MediaQueryData data, {
  double fraction = 0.7,
}) async {
  late double result;
  await tester.pumpWidget(
    MediaQuery(
      data: data,
      child: Builder(
        builder: (context) {
          result = keyboardSafeSheetMaxHeight(context, fraction: fraction);
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return result;
}

void main() {
  group('keyboardSafeSheetMaxHeight', () {
    testWidgets('with no keyboard open, is the plain fraction of screen height', (
      tester,
    ) async {
      final h = await _computedMaxHeight(
        tester,
        const MediaQueryData(size: Size(400, 800)),
        fraction: 0.7,
      );
      expect(h, 560); // 800 * 0.7
    });

    testWidgets(
      'once the keyboard covers enough that the fraction would overflow, '
      'shrinks to the room actually left above the keyboard',
      (tester) async {
        // Screen is 800 tall; the keyboard takes 500, leaving 300 above it.
        // 0.7 * 800 = 560, which would push the sheet's top 260px above y=0 —
        // exactly the "expands into the status bar / notification shade" bug.
        final h = await _computedMaxHeight(
          tester,
          const MediaQueryData(
            size: Size(400, 800),
            viewInsets: EdgeInsets.only(bottom: 500),
          ),
          fraction: 0.7,
        );
        expect(h, 300); // 800 - 0 (no top inset) - 500
      },
    );

    testWidgets('also reserves room for the status bar / notch on top', (
      tester,
    ) async {
      final h = await _computedMaxHeight(
        tester,
        const MediaQueryData(
          size: Size(400, 800),
          padding: EdgeInsets.only(top: 40),
          viewInsets: EdgeInsets.only(bottom: 500),
        ),
        fraction: 0.7,
      );
      expect(h, 260); // 800 - 40 - 500
    });

    testWidgets(
      'never goes below a usable floor even if the keyboard leaves almost no room',
      (tester) async {
        final h = await _computedMaxHeight(
          tester,
          const MediaQueryData(
            size: Size(400, 800),
            viewInsets: EdgeInsets.only(bottom: 780),
          ),
          fraction: 0.7,
        );
        expect(h, 120);
      },
    );
  });

  group('KeyboardSafeSheetHeight', () {
    testWidgets(
      'the sheet never grows taller than the room above the keyboard, '
      'even when its content wants to be much taller',
      (tester) async {
        // Mirrors how showModalBottomSheet actually lays out a sheet: pinned
        // to the bottom of an otherwise-unconstrained overlay. The physical
        // surface has to actually be 400x800 too, or `Align` has nothing to
        // align the sheet's bottom against.
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(top: 40),
              viewInsets: EdgeInsets.only(bottom: 500),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: KeyboardSafeSheetHeight(
                  fraction: 0.8,
                  // A search-result list that would happily take the full
                  // 0.8 * 800 = 640px cap on its own.
                  child: Container(
                    key: const ValueKey('content'),
                    color: Colors.blue,
                    height: 2000,
                  ),
                ),
              ),
            ),
          ),
        );

        final topLeft = tester.getTopLeft(
          find.byType(KeyboardSafeSheetHeight),
        );
        // Total on-screen height is content (260, capped by the room above
        // the keyboard and below the status bar) + the keyboard padding
        // (500) = 760, so the sheet's top must sit at y=40 — flush with the
        // status bar, never above it.
        expect(topLeft.dy, 40);

        final size = tester.getSize(find.byKey(const ValueKey('content')));
        expect(size.height, 260); // 800 - 40 - 500, not 0.8 * 800 = 640
      },
    );

    testWidgets('with no keyboard open, sizes to the plain fraction cap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: KeyboardSafeSheetHeight(
                fraction: 0.7,
                child: Container(
                  key: const ValueKey('content'),
                  color: Colors.blue,
                  height: 2000,
                ),
              ),
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byKey(const ValueKey('content')));
      expect(size.height, 560); // 800 * 0.7
    });
  });
}
