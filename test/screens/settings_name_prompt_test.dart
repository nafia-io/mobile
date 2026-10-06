import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/screens/settings_screen.dart';
import 'package:nafia/widgets/top_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An authenticated session whose name write is local, so the screen's real
/// prompt logic runs without HTTP.
class _FakeAuth extends AuthNotifier {
  _FakeAuth(this._seed);
  final AuthState _seed;
  final saves = <String>[];

  @override
  Future<AuthState> build() async => _seed;

  @override
  Future<String> setDisplayName(String name) async {
    saves.add(name);
    final stored = name.trim();
    state = AsyncData(state.value!.copyWith(displayName: stored));
    return stored;
  }
}

AuthState _session({String? name, String userId = 'u1'}) => AuthState(
  status: AuthStatus.authenticated,
  userId: userId,
  email: 'someone@example.com',
  displayName: name,
);

const _playfulTitle = 'Salaam… and you are?';

Future<_FakeAuth> _openProfile(WidgetTester tester, AuthState session) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _FakeAuth(session);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authProvider.overrideWith(() => auth)],
      child: MaterialApp(theme: NafiaTheme.light, home: const SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

/// Lets any toast run out so no timer outlives the test.
Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pump(kTopToastExitDuration);
}

const _greeting = 'Assalamu alaikum, friend';

/// The name in the Profile header — the one place a name is shown and edited.
Finder _headerName(String text) => find.text(text);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the first visit without a name asks for one, playfully', (
    tester,
  ) async {
    await _openProfile(tester, _session());

    expect(find.text(_playfulTitle), findsOneWidget);
    expect(find.text('Maybe later, inshaAllah'), findsOneWidget);
  });

  testWidgets(
    'answering saves the name, greets them, and shows it in the header',
    (tester) async {
      final auth = await _openProfile(tester, _session());

      await tester.enterText(find.byType(TextField), 'Layla Haddad');
      await tester.pump();
      await tester.tap(find.text('Save my name'));
      await tester.pumpAndSettle();

      expect(auth.saves, ['Layla Haddad']);
      expect(find.text(_playfulTitle), findsNothing);
      expect(find.text('Ahlan, Layla!'), findsOneWidget);
      expect(find.text('Layla Haddad'), findsOneWidget);
      expect(find.text(_greeting), findsNothing);
      await _drainToasts(tester);
    },
  );

  testWidgets(
    'dismissing says there is no rush, and the header greeting stays as the way back',
    (tester) async {
      final auth = await _openProfile(tester, _session());

      await tester.tap(find.text('Maybe later, inshaAllah'));
      await tester.pumpAndSettle();

      expect(find.text(_playfulTitle), findsNothing);
      expect(find.textContaining('No rush!'), findsOneWidget);
      expect(auth.saves, isEmpty);
      // Still no name: the header greets instead, and there is no Name row.
      expect(find.text(_greeting), findsOneWidget);
      expect(find.text('Name'), findsNothing);
      await _drainToasts(tester);
    },
  );

  testWidgets('after a dismissal, opening Profile again does not ask again', (
    tester,
  ) async {
    await _openProfile(tester, _session());
    await tester.tap(find.text('Maybe later, inshaAllah'));
    await tester.pumpAndSettle();
    await _drainToasts(tester);

    // A fresh visit to the screen — same stored preferences.
    await tester.pumpWidget(const SizedBox());
    await _openProfile(tester, _session());

    expect(find.text(_playfulTitle), findsNothing);
  });

  testWidgets(
    'tapping the header greeting, after a dismissal, opens the plain editor and saves',
    (tester) async {
      final auth = await _openProfile(tester, _session());
      await tester.tap(find.text('Maybe later, inshaAllah'));
      await tester.pumpAndSettle();
      await _drainToasts(tester);

      await tester.tap(_headerName(_greeting));
      await tester.pumpAndSettle();
      expect(find.text('Your name'), findsOneWidget);
      expect(find.textContaining('habibi'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Idris Malik');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(auth.saves, ['Idris Malik']);
      expect(find.text('Ahlan, Idris!'), findsOneWidget);
      expect(find.text('Idris Malik'), findsOneWidget);
      await _drainToasts(tester);
    },
  );

  testWidgets(
    'someone who already has a name is never asked, and can still edit it',
    (tester) async {
      final auth = await _openProfile(tester, _session(name: 'Sumayya Ali'));

      expect(find.text(_playfulTitle), findsNothing);
      expect(find.text(_greeting), findsNothing);

      await tester.tap(_headerName('Sumayya Ali'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Sumayya Ali',
      );
      await tester.enterText(find.byType(TextField), 'Sumayya Al-Hashimi');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(auth.saves, ['Sumayya Al-Hashimi']);
      await _drainToasts(tester);
    },
  );

  testWidgets('a second account on the same device is asked in its own right', (
    tester,
  ) async {
    await _openProfile(tester, _session(userId: 'u1'));
    await tester.tap(find.text('Maybe later, inshaAllah'));
    await tester.pumpAndSettle();
    await _drainToasts(tester);

    await tester.pumpWidget(const SizedBox());
    await _openProfile(tester, _session(userId: 'u2'));

    expect(find.text(_playfulTitle), findsOneWidget);
  });
}
