import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account_deletion.dart';
import 'package:nafia/providers/account_deletion_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/screens/delete_account_screen.dart';
import 'package:nafia/widgets/top_toast.dart';

class _FakeApi extends AccountDeletionApi {
  _FakeApi(this.previewResult);

  DeletionPreview previewResult;
  bool fail = false;
  Set<DeletionReason>? sentReasons;
  String? sentComment;
  int deletes = 0;

  @override
  Future<DeletionPreview> preview() async => previewResult;

  @override
  Future<void> delete({
    required Set<DeletionReason> reasons,
    String? comment,
  }) async {
    deletes++;
    if (fail) throw Exception('server down');
    sentReasons = reasons;
    sentComment = comment;
  }
}

class _Session extends AuthNotifier {
  int ended = 0;
  int loggedOut = 0;

  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    userId: 'u1',
    email: 'amina@example.com',
  );

  @override
  Future<void> endDeletedSession() async => ended++;

  @override
  Future<void> logout() async => loggedOut++;
}

/// The delete-account screen: a pause, not a dialog. It says what goes, warns
/// about a subscription that would go on billing, asks (optionally) why, keeps
/// "Delete" locked for a countdown, and ends on a farewell.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _FakeApi api;
  late _Session session;

  const preview = DeletionPreview();

  Future<void> pump(
    WidgetTester tester, {
    DeletionPreview p = preview,
    Size size = const Size(390, 2000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api = _FakeApi(p);
    session = _Session();
    final router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(path: '/settings', builder: (_, _) => const Text('SETTINGS')),
        GoRoute(
          path: '/delete',
          builder: (_, _) => const DeleteAccountScreen(animate: false),
        ),
        GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountDeletionApiProvider.overrideWithValue(api),
          authProvider.overrideWith(() => session),
        ],
        child: MaterialApp.router(
          theme: NafiaTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/delete');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  final deleteButton = find.byKey(const ValueKey('delete-account-button'));

  Future<void> toWhy(WidgetTester tester) async {
    await tester.tap(find.text('Continue to delete'));
    await tester.pumpAndSettle();
  }

  Future<void> unlock(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('page one says what deleting means, in general terms', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('BEFORE YOU GO'), findsOneWidget);
    expect(find.text('Your banks are disconnected'), findsOneWidget);
    expect(find.text('Your history is erased'), findsOneWidget);
    expect(find.text('Your plans are erased'), findsOneWidget);
    expect(find.text('This can’t be undone.'), findsOneWidget);
    // Nothing to delete with here: the button lives on the reasons page.
    expect(deleteButton, findsNothing);
    expect(find.bySemanticsLabel('Step 1 of 2'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('Keep my account is the white button, and closes the flow', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Keep my account'));
    await tester.pumpAndSettle();
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(api.deletes, 0);
  });

  testWidgets('the reasons get a page of their own, and back returns', (
    tester,
  ) async {
    await pump(tester);
    await toWhy(tester);
    expect(find.text('Why are you leaving?'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 2 of 2'), findsOneWidget);
    for (final r in DeletionReason.values) {
      expect(find.text(r.label), findsOneWidget);
    }

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('BEFORE YOU GO'), findsOneWidget);
  });

  testWidgets('Delete stays locked for the countdown from the reasons page', (
    tester,
  ) async {
    await pump(tester);
    // Time on page one does not count down.
    await tester.pump(const Duration(seconds: 10));
    // Not pumpAndSettle: that would run the countdown to the end.
    await tester.tap(find.text('Continue to delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.bySemanticsLabel(RegExp('available in [1-5] seconds')),
      findsOneWidget,
    );

    await tester.tap(deleteButton);
    await tester.pump();
    expect(api.deletes, 0, reason: 'a tap before the countdown does nothing');

    await unlock(tester);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(api.deletes, 1);
  });

  testWidgets('the reasons and the comment go with the deletion', (
    tester,
  ) async {
    await pump(tester);
    await toWhy(tester);
    await tester.tap(find.text('It costs too much'));
    await tester.tap(find.text("It's missing something I need"));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('deletion-comment')),
      'I needed shared budgets.',
    );
    await unlock(tester);

    await tester.tap(deleteButton);
    await tester.pumpAndSettle();

    expect(api.sentReasons, {
      DeletionReason.tooExpensive,
      DeletionReason.missingFeature,
    });
    expect(api.sentComment, 'I needed shared budgets.');
  });

  testWidgets('no reason is fine — nothing is asked of them', (tester) async {
    await pump(tester);
    await toWhy(tester);
    await unlock(tester);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(api.sentReasons, isEmpty);
    expect(api.sentComment, isNull);
  });

  testWidgets('taking a break offers signing out instead', (tester) async {
    await pump(tester);
    await toWhy(tester);
    await tester.tap(find.text("I'm just taking a break"));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out instead'));
    await tester.pumpAndSettle();

    expect(session.loggedOut, 1);
    expect(api.deletes, 0);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('a store subscription that would go on billing is called out', (
    tester,
  ) async {
    await pump(
      tester,
      p: const DeletionPreview(
        subscription: DeletionSubscription(
          billing: DeletionBilling.appStore,
          renews: true,
          continuesAfterDeletion: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Your subscription won’t stop on its own'),
      findsOneWidget,
    );
    expect(find.textContaining('billed by the App Store'), findsOneWidget);
  });

  testWidgets('a Nafia-billed one is said to end with the account', (
    tester,
  ) async {
    await pump(
      tester,
      p: const DeletionPreview(
        subscription: DeletionSubscription(
          billing: DeletionBilling.nafia,
          renews: true,
          continuesAfterDeletion: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Your subscription ends with your account'),
      findsOneWidget,
    );
  });

  testWidgets(
    'once deleted: the session ends locally, a farewell, then sign-in',
    (tester) async {
      await pump(tester);
      await toWhy(tester);
      await unlock(tester);

      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(session.ended, 1);
      expect(session.loggedOut, 0, reason: 'no call may carry the dead token');
      expect(find.text('ACCOUNT DELETED'), findsOneWidget);
      expect(find.textContaining('amina@example.com'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('LOGIN'), findsOneWidget);
    },
  );

  testWidgets('a failed deletion says so and stays', (tester) async {
    await pump(tester);
    api.fail = true;
    await toWhy(tester);
    await unlock(tester);

    await tester.tap(deleteButton);
    await tester.pump();
    await tester.pump();

    expect(
      find.text("Couldn't delete your account. Please try again."),
      findsOneWidget,
    );
    expect(session.ended, 0);
    expect(find.text('ACCOUNT DELETED'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(kTopToastExitDuration);
  });

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    testWidgets('both pages lay out at ${size.width}×${size.height}', (
      tester,
    ) async {
      await pump(tester, size: size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await toWhy(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
