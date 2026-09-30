import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/copyable_line.dart';
import 'package:nafia/widgets/top_toast.dart';

/// [CopyableLine] exists for exactly one reason: the naive `Row([Flexible(text),
/// gap, icon])` shifts the *text's* own center away from wherever the row is
/// meant to sit centered under — the icon's width only pushes from one side.
/// These tests pin the structural fix (a mirrored, invisible clone of the
/// real button, not a guessed spacer size) rather than the visual result,
/// since "looks centered" isn't something a widget test can see.
final _settleExit = kTopToastExitDuration + const Duration(milliseconds: 20);

/// The real, interactive button — the row also carries an invisible clone of
/// this same widget for measurement, so `find.byType(CopyIconButton)` alone
/// would match both.
final _realButton = find.byKey(const ValueKey('copyable_line_button'));

void main() {
  Future<void> pump(WidgetTester tester, {required String text}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: CopyableLine(
                  text: text,
                  copyValue: text,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      );

  /// The actual invariant: whatever [CopyIconButton] measures as, the leading
  /// spacer must measure the same — that's what keeps the two sides of the
  /// row equal, and therefore the centered text truly centered, without
  /// either widget hardcoding a number the other has to remember to match.
  Future<void> expectSymmetric(WidgetTester tester) async {
    final rowLeft = tester.getTopLeft(find.byType(Row)).dx;
    final rowRight = tester.getTopRight(find.byType(Row)).dx;
    final textLeft = tester.getTopLeft(find.byType(Text)).dx;
    final textRight = tester.getTopRight(find.byType(Text)).dx;
    final buttonWidth = tester.getSize(_realButton).width;

    final leadingGap = textLeft - rowLeft;
    final trailingGap = rowRight - textRight;

    expect(
      leadingGap,
      closeTo(buttonWidth, 0.5),
      reason: 'the spacer must mirror the button\'s real width',
    );
    expect(trailingGap, closeTo(buttonWidth, 0.5));
    expect(
      leadingGap,
      closeTo(trailingGap, 0.5),
      reason: 'both sides equal is what makes the text centered',
    );
  }

  testWidgets('a short text still centers correctly, not just a long one', (
    tester,
  ) async {
    await pump(tester, text: 'Hi');
    await expectSymmetric(tester);
  });

  testWidgets(
    'a long text spanning nearly the full width still centers correctly',
    (tester) async {
      await pump(tester, text: 'International Money Transfer Services LLC');
      await expectSymmetric(tester);
    },
  );

  testWidgets('a text right at the wrap boundary still centers correctly', (
    tester,
  ) async {
    await pump(tester, text: 'A Reasonably Long Merchant Name Co');
    await expectSymmetric(tester);
  });

  testWidgets('long text is ellipsized rather than overflowing the sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: CopyableLine(
                text:
                    'A Genuinely Very Long Merchant Name That Would Never Fit On Two Lines At This Font Size No Matter What',
                copyValue: 'x',
                style: const TextStyle(fontSize: 20),
                maxLines: 2,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.takeException(),
      isNull,
      reason: 'must not overflow, even at the row\'s narrower available width',
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('the copy button copies the value and confirms it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: CopyableLine(
                text: 'Rocket Money',
                copyValue: 'ORIG CO NAME:Rocket Savings',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      ),
    );

    String? clipped;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData')
          clipped = (call.arguments as Map)['text'] as String?;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.tap(_realButton);
    await tester.pump();

    expect(clipped, 'ORIG CO NAME:Rocket Savings');
    expect(find.text('Copied'), findsOneWidget);

    dismissTopToast();
    await tester.pump(_settleExit);
  });
}
