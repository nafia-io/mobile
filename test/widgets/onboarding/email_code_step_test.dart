import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/services/auth_flow.dart';
import 'package:nafia/widgets/onboarding/code_input.dart';
import 'package:nafia/widgets/onboarding/email_code_step.dart';

/// The code step: everything a person waiting on an email needs is on the step
/// itself — where it went, how long it lasts, what was wrong, when to ask
/// again — and the code is checked the moment it is whole.
void main() {
  late DateTime now;
  late List<String> submitted;
  late List<AuthOutcome> answers;
  late int resends;
  late CodeRequestOutcome resendAnswer;
  late int backs;

  final field = find.byKey(const ValueKey('code-input-field'));

  Future<void> pump(
    WidgetTester tester, {
    Duration expiresIn = const Duration(minutes: 5),
    Duration resendIn = const Duration(seconds: 30),
  }) async {
    now = DateTime(2026, 10, 5, 12);
    submitted = [];
    answers = [];
    resends = 0;
    resendAnswer = const CodeSent();
    backs = 0;
    final start = now;
    var expiresAt = start.add(expiresIn);
    var resendAt = start.add(resendIn);
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Padding(
              padding: const EdgeInsets.all(24),
              child: EmailCodeStep(
                email: 'amina@example.com',
                expiresAt: expiresAt,
                resendAt: resendAt,
                blinkCaret: false,
                now: () => now,
                onBack: () => backs++,
                onSubmit: (code) async {
                  submitted.add(code);
                  return answers.isEmpty
                      ? const AuthSucceeded(newAccount: true)
                      : answers.removeAt(0);
                },
                onResend: () async {
                  resends++;
                  if (resendAnswer is CodeSent) {
                    setState(() {
                      expiresAt = now.add(const Duration(minutes: 5));
                      resendAt = now.add(const Duration(seconds: 30));
                    });
                  }
                  return resendAnswer;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Moves the injected clock and lets the once-a-second tick redraw.
  Future<void> wait(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  CodeInput boxes(WidgetTester tester) =>
      tester.widget<CodeInput>(find.byType(CodeInput));

  testWidgets('says where the code went, and counts down its life', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('amina@example.com'), findsOneWidget);
    expect(find.text('Enter the 6-digit code we sent to'), findsOneWidget);
    expect(find.text('Code expires in 5:00'), findsOneWidget);

    await wait(tester, const Duration(seconds: 61));
    expect(find.text('Code expires in 3:59'), findsOneWidget);
  });

  testWidgets('the sixth digit submits — no button to find', (tester) async {
    await pump(tester);
    await tester.enterText(field, '48291');
    await tester.pump();
    expect(submitted, isEmpty);

    await tester.enterText(field, '482913');
    // Not pumpAndSettle: once confirmed, the button keeps spinning while the
    // screen moves on.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(submitted, ['482913']);
    expect(boxes(tester).state, CodeInputState.success);
    expect(find.text('Email confirmed'), findsOneWidget);
  });

  testWidgets('a pasted "482 913" lands whole, digits only', (tester) async {
    await pump(tester);
    await tester.enterText(field, '482 913');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(submitted, ['482913']);
  });

  testWidgets('a wrong code shakes, says so, clears, and the message waits '
      'for the next digit', (tester) async {
    await pump(tester);
    answers.add(
      const AuthCodeRejected(
        "That code isn't right. 4 tries left.",
        reason: CodeRejection.invalid,
        attemptsRemaining: 4,
      ),
    );

    await tester.enterText(field, '000000');
    await tester.pump();
    await tester.pump();
    expect(boxes(tester).state, CodeInputState.error);
    expect(boxes(tester).shakeTick, 1);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text("That code isn't right. 4 tries left."), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(boxes(tester).enabled, isTrue);

    await tester.enterText(field, '4');
    await tester.pumpAndSettle();
    expect(find.text("That code isn't right. 4 tries left."), findsNothing);
  });

  testWidgets('a burned code closes the boxes and puts "Send a new code" '
      'first', (tester) async {
    await pump(tester, resendIn: Duration.zero);
    answers.add(
      const AuthCodeRejected(
        'Too many tries. Send yourself a new code.',
        reason: CodeRejection.tooManyAttempts,
      ),
    );

    await tester.enterText(field, '000000');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(boxes(tester).enabled, isFalse);
    expect(
      find.text('Too many tries. Send yourself a new code.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Send a new code'));
    await tester.pumpAndSettle();
    expect(resends, 1);
    expect(boxes(tester).enabled, isTrue);
    expect(
      find.text('New code sent. Only the newest one works.'),
      findsOneWidget,
    );
  });

  testWidgets('a locked account closes the boxes and holds back a new code '
      'until the server says', (tester) async {
    await pump(tester, resendIn: Duration.zero);
    answers.add(
      const AuthCodeRejected(
        'Too many incorrect codes. Try again in 25 minutes.',
        reason: CodeRejection.locked,
        retryAfter: Duration(minutes: 25),
      ),
    );

    await tester.enterText(field, '000000');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(boxes(tester).enabled, isFalse);
    expect(
      find.text('Too many incorrect codes. Try again in 25 minutes.'),
      findsOneWidget,
    );
    expect(find.text('Send a new code'), findsNothing);
    expect(
      find.text("Didn't get it? Check spam, or resend in 25:00"),
      findsOneWidget,
    );
  });

  testWidgets('resending waits its turn, with the seconds shown', (
    tester,
  ) async {
    await pump(tester);
    expect(
      find.text("Didn't get it? Check spam, or resend in 0:30"),
      findsOneWidget,
    );
    expect(find.text('Send a new code'), findsNothing);

    await wait(tester, const Duration(seconds: 30));
    expect(find.text('Send a new code'), findsOneWidget);

    await tester.tap(find.text('Send a new code'));
    await tester.pumpAndSettle();
    expect(resends, 1);
    // The new code's own wait.
    expect(
      find.text("Didn't get it? Check spam, or resend in 0:30"),
      findsOneWidget,
    );
  });

  testWidgets('when time runs out the boxes close and say why', (tester) async {
    await pump(tester);
    await wait(tester, const Duration(minutes: 5));

    expect(
      find.text('This code has expired. Send yourself a new one.'),
      findsOneWidget,
    );
    expect(boxes(tester).enabled, isFalse);
  });

  testWidgets('Change and the chevron both go back to the form', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Change'));
    await tester.tap(find.byTooltip('Back'));
    expect(backs, 2);
  });

  testWidgets('iOS can offer the code from Mail', (tester) async {
    await pump(tester);
    final f = tester.widget<TextField>(field);
    expect(f.autofillHints, contains(AutofillHints.oneTimeCode));
    expect(f.keyboardType, TextInputType.number);
  });

  for (final width in const [320.0, 390.0]) {
    testWidgets('lays out without overflow at $width wide', (tester) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester);
      expect(tester.takeException(), isNull);
      // Six boxes, each still a comfortable touch target.
      final box = tester.getSize(find.byType(CodeInput));
      expect((box.width - 5 * 8) / 6, greaterThanOrEqualTo(36));
    });
  }
}
