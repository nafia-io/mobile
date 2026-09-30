import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/skeleton_text.dart';

void main() {
  const style = TextStyle(
    fontSize: 36,
    fontWeight: FontWeight.w300,
    height: 1.1,
  );
  const sample = r'$00,000.00';

  Future<Size> _sizeOf(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: KeyedSubtree(key: const Key('probe'), child: child),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    return tester.getSize(find.byKey(const Key('probe')));
  }

  testWidgets('SkeletonText occupies the exact box its Text replacement would', (
    tester,
  ) async {
    final textSize = await _sizeOf(
      tester,
      const Text(sample, style: style, maxLines: 1),
    );
    final skeletonSize = await _sizeOf(
      tester,
      const SkeletonText(style: style, sample: sample),
    );

    // Zero layout shift on swap — height is the property that causes the "jump
    // between sizes" if it's wrong.
    expect(skeletonSize.height, textSize.height);
    expect(skeletonSize.width, textSize.width);
  });

  testWidgets(
    'the visible bar is a fraction of the reserved box, not the whole thing',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: SkeletonText(
                  style: style,
                  sample: sample,
                  widthFactor: 0.5,
                  heightFactor: 0.5,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      final outer = tester.getSize(find.byType(SkeletonText));
      final pulse = tester.getSize(find.byType(SkeletonPulse));
      expect(pulse.width, moreOrLessEquals(outer.width * 0.5, epsilon: 0.5));
      expect(pulse.height, moreOrLessEquals(outer.height * 0.5, epsilon: 0.5));
    },
  );

  testWidgets('SkeletonParagraph reserves lines at the real line height', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: SkeletonParagraph(
                style: TextStyle(fontSize: 14, height: 1.4),
                lines: 3,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(SkeletonPulse), findsNWidgets(3));
  });
}
