import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/top_toast.dart';

Widget _appWith(Widget Function(BuildContext) childBuilder) {
  return MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: Builder(builder: childBuilder)),
  );
}

/// A dismissed toast stays mounted (mid exit-animation) for
/// [kTopToastExitDuration] before it's actually removed and its Timer
/// cleared. Every test that dismisses a toast -- explicitly or via its own
/// auto-timer -- must pump past this, or the still-pending removal Timer
/// trips flutter_test's end-of-test "no pending timers" invariant check.
///
/// find.text() doesn't care whether the enter animation has finished --
/// text renders from the very first frame a toast is added -- so none of
/// these tests pump past kTopToastEnterDuration just to check presence;
/// doing so only eats into whatever duration window the test is trying to
/// stay within.
final _settleExit = kTopToastExitDuration + const Duration(milliseconds: 20);

void main() {
  testWidgets('shows above an already-open dialog, unlike a plain SnackBar', (
    tester,
  ) async {
    late BuildContext rootContext;
    await tester.pumpWidget(
      _appWith((context) {
        rootContext = context;
        return const SizedBox();
      }),
    );

    // Open a dialog first, simulating an already-open modal sheet.
    unawaited(
      showDialog<void>(
        context: rootContext,
        builder: (_) => const AlertDialog(content: Text('Dialog content')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dialog content'), findsOneWidget);

    // showTopToast, called with the dialog's own context (as a sheet would),
    // must still render on top of the dialog rather than behind it.
    final dialogContext = tester.element(find.text('Dialog content'));
    showTopToast(dialogContext, message: 'Rule created');
    await tester.pump();

    expect(find.text('Rule created'), findsOneWidget);
    expect(find.text('Dialog content'), findsOneWidget);

    dismissTopToast();
    await tester.pump(_settleExit);
  });

  testWidgets('sits above the on-screen keyboard rather than behind it', (
    tester,
  ) async {
    const keyboardHeight = 300.0;
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboardHeight * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    showTopToast(context, message: 'Could not create account');
    await tester.pump();
    await tester.pump(kTopToastEnterDuration);

    final keyboardTop =
        tester.view.physicalSize.height / tester.view.devicePixelRatio -
        keyboardHeight;
    final toastBottom = tester
        .getBottomLeft(find.text('Could not create account'))
        .dy;
    expect(toastBottom, lessThanOrEqualTo(keyboardTop));

    dismissTopToast();
    await tester.pump(_settleExit);
  });

  testWidgets('a second, different toast stacks above the first', (
    tester,
  ) async {
    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    showTopToast(context, message: 'First');
    await tester.pump();
    expect(find.text('First'), findsOneWidget);

    showTopToast(context, message: 'Second');
    await tester.pump();

    // Both visible at once, not one replacing the other.
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);

    // Let the enter animation actually finish -- SizeTransition means each
    // toast's real geometry (not just its presence in the tree) depends on
    // animation progress, and getTopLeft needs real geometry.
    await tester.pump(kTopToastEnterDuration);

    // Newest renders last (bottom-most, closest to where it slid in),
    // pushing the older one up above it.
    final firstY = tester.getTopLeft(find.text('First')).dy;
    final secondY = tester.getTopLeft(find.text('Second')).dy;
    expect(secondY, greaterThan(firstY));

    dismissTopToast();
    await tester.pump(_settleExit);
  });

  testWidgets(
    'showing the same message again renews its timer instead of stacking a duplicate',
    (tester) async {
      await tester.pumpWidget(_appWith((context) => const SizedBox()));
      final context = tester.element(find.byType(SizedBox));

      showTopToast(
        context,
        message: 'Could not update category.',
        duration: const Duration(milliseconds: 300),
      );
      await tester.pump();
      expect(find.text('Could not update category.'), findsOneWidget);

      // Halfway through the original 300ms duration, show the identical
      // message again -- should renew the timer (new deadline: 150+300 =
      // 450ms from t=0), not add a second toast.
      await tester.pump(const Duration(milliseconds: 150));
      showTopToast(
        context,
        message: 'Could not update category.',
        duration: const Duration(milliseconds: 300),
      );
      await tester.pump();
      expect(find.text('Could not update category.'), findsOneWidget);

      // t=350ms: past the *original* deadline (300ms) but well before the
      // renewed one (450ms) -- still showing proves the renewal won, not
      // the original timer.
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Could not update category.'), findsOneWidget);

      // t=460ms: past the renewed deadline.
      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(_settleExit);
      expect(find.text('Could not update category.'), findsNothing);
    },
  );

  testWidgets(
    'renewing the same message while it is mid-exit revives it instead of stacking a duplicate',
    (tester) async {
      await tester.pumpWidget(_appWith((context) => const SizedBox()));
      final context = tester.element(find.byType(SizedBox));

      showTopToast(
        context,
        message: 'Could not update sadaqah status.',
        duration: const Duration(milliseconds: 200),
      );
      await tester.pump();
      expect(find.text('Could not update sadaqah status.'), findsOneWidget);

      // Past the deadline: the auto-timer has fired, so this toast is now
      // "dismissing" (mid exit-animation) but not yet actually removed --
      // that removal is still kTopToastExitDuration away.
      await tester.pump(const Duration(milliseconds: 210));
      expect(find.text('Could not update sadaqah status.'), findsOneWidget);

      // A renewal lands right in that window -- must revive the existing
      // entry, not spawn a second one.
      showTopToast(
        context,
        message: 'Could not update sadaqah status.',
        duration: const Duration(milliseconds: 200),
      );
      await tester.pump();
      expect(find.text('Could not update sadaqah status.'), findsOneWidget);

      // The *original* scheduled removal (from the first dismiss) would
      // land around here -- confirm it didn't fire and wipe out the
      // revived toast.
      await tester.pump(kTopToastExitDuration);
      expect(find.text('Could not update sadaqah status.'), findsOneWidget);

      // Only the *renewed* deadline should actually dismiss it.
      await tester.pump(const Duration(milliseconds: 210));
      await tester.pump(
        kTopToastExitDuration + const Duration(milliseconds: 20),
      );
      expect(find.text('Could not update sadaqah status.'), findsNothing);
    },
  );

  testWidgets('auto-dismisses after its duration', (tester) async {
    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    showTopToast(
      context,
      message: 'Bye soon',
      duration: const Duration(milliseconds: 500),
    );
    await tester.pump();
    expect(find.text('Bye soon'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(_settleExit);
    expect(find.text('Bye soon'), findsNothing);
  });

  testWidgets('tapping the action calls onAction and dismisses', (
    tester,
  ) async {
    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    var tapped = false;
    showTopToast(
      context,
      message: 'View it',
      actionLabel: 'View rule',
      onAction: () => tapped = true,
    );
    await tester.pump();
    // Real (non-zero) geometry needed before it can be tapped.
    await tester.pump(kTopToastEnterDuration);

    await tester.tap(find.text('View rule'));
    await tester.pump();
    await tester.pump(_settleExit);

    expect(tapped, isTrue);
    expect(find.text('View it'), findsNothing);
  });

  testWidgets('the close button dismisses just that one toast', (tester) async {
    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    showTopToast(context, message: 'First');
    await tester.pump();
    showTopToast(context, message: 'Second');
    await tester.pump();
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    // Real (non-zero) geometry needed before either can be tapped.
    await tester.pump(kTopToastEnterDuration);

    // Two close buttons on screen -- tap the first toast's.
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pump();
    await tester.pump(_settleExit);

    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);

    dismissTopToast();
    await tester.pump(_settleExit);
  });

  testWidgets('dismissTopToast removes every showing toast', (tester) async {
    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    showTopToast(context, message: 'Gone soon');
    await tester.pump();
    showTopToast(context, message: 'Also gone soon');
    await tester.pump();
    expect(find.text('Gone soon'), findsOneWidget);
    expect(find.text('Also gone soon'), findsOneWidget);

    dismissTopToast();
    await tester.pump();
    await tester.pump(_settleExit);
    expect(find.text('Gone soon'), findsNothing);
    expect(find.text('Also gone soon'), findsNothing);
  });

  testWidgets('rises into place on enter rather than appearing at rest', (
    tester,
  ) async {
    await tester.pumpWidget(_appWith((context) => const SizedBox()));
    final context = tester.element(find.byType(SizedBox));

    showTopToast(context, message: 'Rising');
    await tester.pump();
    final midY = tester.getTopLeft(find.text('Rising')).dy;

    await tester.pump(kTopToastEnterDuration);
    final restY = tester.getTopLeft(find.text('Rising')).dy;

    // Early in the enter animation the card sits lower (still offset by the
    // slide) than once it settles at rest -- confirms the rise is actually
    // happening, not just present in the widget tree.
    expect(midY, greaterThan(restY));

    dismissTopToast();
    await tester.pump(_settleExit);
  });

  testWidgets(
    'dismissing actually plays the exit animation, not an instant vanish',
    (tester) async {
      await tester.pumpWidget(_appWith((context) => const SizedBox()));
      final context = tester.element(find.byType(SizedBox));

      showTopToast(context, message: 'Sinking');
      await tester.pump();
      await tester.pump(kTopToastEnterDuration); // let it settle at rest
      final restY = tester.getTopLeft(find.text('Sinking')).dy;

      dismissTopToast();
      await tester.pump(); // dismiss requested -- the reverse should start now
      await tester.pump(
        Duration(milliseconds: kTopToastExitDuration.inMilliseconds ~/ 2),
      );

      // Still mid-exit, not yet actually removed.
      expect(find.text('Sinking'), findsOneWidget);

      final midY = tester.getTopLeft(find.text('Sinking')).dy;
      expect(
        midY,
        greaterThan(restY),
        reason:
            'dismissing should sink the toast back down as it exits, '
            'not hold it at rest until it abruptly vanishes',
      );

      await tester.pump(_settleExit);
      expect(find.text('Sinking'), findsNothing);
    },
  );
}
