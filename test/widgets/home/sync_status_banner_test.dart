import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/sync_status.dart';
import 'package:nafia/providers/sync_status_provider.dart';
import 'package:nafia/widgets/animated_banner.dart';
import 'package:nafia/widgets/home/sync_status_banner.dart';

/// Holds a fixed state and records taps on Retry; nothing here touches the network.
class _Stub extends SyncStatusNotifier {
  _Stub(this._seed);
  final SyncStatusState _seed;
  int retries = 0;

  @override
  SyncStatusState build() => _seed;

  @override
  Future<void> retry() async => retries++;

  void emit(SyncStatusState next) => state = next;
}

Widget _host(_Stub stub) => ProviderScope(
  overrides: [syncStatusProvider.overrideWith(() => stub)],
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: const Scaffold(body: SyncStatusBanner()),
  ),
);

/// Lets the 420 ms entrance play. Not `pumpAndSettle`: a spinning progress indicator never settles.
Future<void> _enter(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// [AnimatedBanner] keeps its last child mounted while it animates out, so "gone" is its `visible`
/// flag rather than the absence of the text.
bool _bannerVisible(WidgetTester tester) =>
    tester.widget<AnimatedBanner>(find.byType(AnimatedBanner)).visible;

void main() {
  const syncing = SyncStatusState(phase: SyncPhase.syncing, revision: 0);

  testWidgets('shows while data is still arriving', (tester) async {
    await tester.pumpWidget(_host(_Stub(syncing)));
    await _enter(tester);

    expect(find.text('Syncing your accounts'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('is absent when nothing is in progress', (tester) async {
    await tester.pumpWidget(
      _host(_Stub(const SyncStatusState(phase: SyncPhase.idle, revision: 3))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Syncing your accounts'), findsNothing);
    expect(find.text("Couldn't finish syncing"), findsNothing);
  });

  testWidgets('stays up while the app pulls in the new data, then clears', (
    tester,
  ) async {
    final stub = _Stub(syncing);
    await tester.pumpWidget(_host(stub));
    await _enter(tester);

    // The server is done, but the old figures are still on screen.
    stub.emit(
      const SyncStatusState(
        phase: SyncPhase.idle,
        revision: 0,
        refreshing: true,
      ),
    );
    await tester.pump();
    expect(find.text('Syncing your accounts'), findsOneWidget);

    expect(_bannerVisible(tester), isTrue);

    // Fresh figures are in.
    stub.emit(const SyncStatusState(phase: SyncPhase.idle, revision: 1));
    await tester.pump();
    expect(_bannerVisible(tester), isFalse);
  });

  testWidgets(
    'a failed sync offers Retry and says accounts are still connected',
    (tester) async {
      final stub = _Stub(
        const SyncStatusState(phase: SyncPhase.failed, revision: 1),
      );
      await tester.pumpWidget(_host(stub));
      await _enter(tester);

      expect(find.text("Couldn't finish syncing"), findsOneWidget);
      expect(find.textContaining('still connected'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text('Retry'));
      expect(stub.retries, 1);
    },
  );

  testWidgets('has no dismiss affordance — it clears itself', (tester) async {
    await tester.pumpWidget(_host(_Stub(syncing)));
    await _enter(tester);

    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });
}
