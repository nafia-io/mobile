import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/models/link_quota.dart';
import 'package:nafia/widgets/accounts/connect_bank_sheet.dart';

BankConnection bank(String name) => BankConnection(
  externalId: name,
  institutionName: name,
  status: ConnectionStatus.active,
  linkedAt: DateTime.utc(2026, 9, 1),
  accounts: const [],
);

LinkQuota quota({
  required int active,
  int pending = 0,
  required int remaining,
}) => LinkQuota(
  limit: 5,
  active: active,
  pendingRelease: pending,
  remaining: remaining,
  canLink: remaining > 0,
  resetsAt: DateTime.utc(2026, 11, 1, 12),
);

Future<void> open(
  WidgetTester tester,
  List<BankConnection> connections,
  LinkQuota? quota,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showConnectBankSheet(context, connections, quota: quota),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows usage and keeps "Connect a new bank" while room remains', (
    tester,
  ) async {
    await open(tester, [
      bank('Chase'),
    ], quota(active: 3, pending: 1, remaining: 1));

    expect(find.text('4 of 5'), findsOneWidget);
    expect(find.textContaining('1 bank you disconnected'), findsOneWidget);
    expect(find.text('Connect a new bank'), findsOneWidget);
  });

  testWidgets('at the cap it explains instead of offering a new bank', (
    tester,
  ) async {
    await open(tester, [bank('Chase')], quota(active: 5, remaining: 0));

    expect(find.text('5 of 5'), findsOneWidget);
    expect(find.textContaining('add accounts'), findsOneWidget);
    expect(find.text('Connect a new bank'), findsNothing);
    expect(find.text('Chase'), findsOneWidget);
  });

  testWidgets('with every slot pending rollover there is nothing to choose', (
    tester,
  ) async {
    await open(tester, const [], quota(active: 0, pending: 5, remaining: 0));

    expect(find.textContaining('keep counting until'), findsOneWidget);
    expect(find.text('Connect a new bank'), findsNothing);
  });

  testWidgets('without a quota it behaves as before', (tester) async {
    await open(tester, [bank('Chase')], null);

    expect(find.text('Connect a new bank'), findsOneWidget);
    expect(find.textContaining('of 5'), findsNothing);
  });
}
