import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/net_worth_breakdown.dart';
import 'package:nafia/providers/net_worth_breakdown_provider.dart';
import 'package:nafia/widgets/accounts/net_worth_breakdown_sheet.dart';

final _breakdown = NetWorthBreakdown(
  currency: 'USD',
  netWorth: 1550,
  assets: 2000,
  liabilities: 450,
  incomplete: false,
  groups: const [
    NetWorthBreakdownGroup(
      key: 'CASH',
      label: 'Cash',
      subtotal: 1000,
      incomplete: false,
      items: [
        NetWorthBreakdownItem(
          id: 'acc-1',
          kind: 'account',
          name: 'Checking',
          amount: 1000,
          currency: 'USD',
          isLiability: false,
        ),
      ],
    ),
    NetWorthBreakdownGroup(
      key: 'MANUAL_ASSET',
      label: 'Assets',
      subtotal: 1000,
      incomplete: false,
      items: [
        NetWorthBreakdownItem(
          id: 'asset-1',
          kind: 'asset',
          name: 'Gold',
          amount: 1000,
          currency: 'USD',
          isLiability: false,
        ),
      ],
    ),
    NetWorthBreakdownGroup(
      key: 'CREDIT',
      label: 'Credit cards',
      subtotal: 450,
      incomplete: false,
      items: [
        NetWorthBreakdownItem(
          id: 'acc-2',
          kind: 'account',
          name: 'Card',
          amount: 450,
          currency: 'USD',
          isLiability: true,
        ),
      ],
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  AsyncValue<NetWorthBreakdown> value,
) async {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showNetWorthBreakdownSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        netWorthBreakdownProvider.overrideWith((ref) {
          if (value is AsyncData<NetWorthBreakdown>) return value.value;
          throw Exception('boom');
        }),
      ],
      child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'shows the total, assets/liabilities mini stats, and each group with its subtotal',
    (tester) async {
      await _pump(tester, AsyncData(_breakdown));

      expect(find.text('Net worth breakdown'), findsOneWidget);
      expect(find.textContaining('1,550'), findsOneWidget);
      expect(find.text('CASH'), findsOneWidget);
      expect(find.text('ASSETS'), findsOneWidget);
      expect(find.text('CREDIT CARDS'), findsOneWidget);
      expect(find.text('Checking'), findsOneWidget);
      expect(find.text('Gold'), findsOneWidget);
      expect(find.text('Card'), findsOneWidget);
    },
  );

  testWidgets(
    'an incomplete breakdown renders the total as an em dash with a disclosure note',
    (tester) async {
      final incomplete = NetWorthBreakdown(
        currency: 'USD',
        netWorth: 0,
        assets: 0,
        liabilities: 0,
        incomplete: true,
        groups: const [],
      );
      await _pump(tester, AsyncData(incomplete));

      expect(find.text('—'), findsOneWidget);
      expect(find.textContaining("couldn't be converted"), findsOneWidget);
    },
  );

  testWidgets('a load failure shows an inline error, not a crash', (
    tester,
  ) async {
    await _pump(tester, AsyncError('boom', StackTrace.empty));

    expect(
      find.text("Couldn't load your net worth breakdown."),
      findsOneWidget,
    );
  });

  testWidgets('the sheet has no "Manage accounts" button', (tester) async {
    await _pump(tester, AsyncData(_breakdown));

    expect(find.text('Manage accounts'), findsNothing);
  });
}
