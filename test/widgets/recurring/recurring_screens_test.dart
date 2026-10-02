import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/recurring_stream.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/recurring_provider.dart';
import 'package:nafia/screens/recurring_detail_screen.dart';
import 'package:nafia/services/api_service.dart';
import 'package:nafia/screens/recurring_screen.dart';

/// A stream's transactions without the network: holds [loaded] of a [total],
/// and counts how many times the screen asked for more.
class _FakeCharges extends RecurringTransactionsNotifier {
  _FakeCharges(super.streamId, this.loaded, this.total, this.calls);

  final List<Transaction> loaded;
  final int total;
  final List<String> calls;

  @override
  RecurringTransactionsState build() => RecurringTransactionsState(
    transactions: loaded,
    total: total,
    isLoading: false,
  );

  @override
  Future<void> loadMore() async => calls.add('more');
}

class _StubAccounts extends AccountsNotifier {
  @override
  Future<void> fetch() async {}
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime _daysFromToday(int n) {
  final t = _today();
  return DateTime(t.year, t.month, t.day + n);
}

/// A stream whose *next* charge lands [dueIn] days from now (WEEKLY steps by 7).
RecurringStream weekly(
  String id,
  String name,
  double amount, {
  required int dueIn,
  String kind = 'SUBSCRIPTION',
  String? category,
}) => RecurringStream.fromJson({
  'streamId': id,
  'merchantName': name,
  'description': name.toUpperCase(),
  'category': category,
  'frequency': 'WEEKLY',
  'lastAmount': amount,
  'averageAmount': amount,
  'isoCurrencyCode': 'USD',
  'isActive': true,
  'status': 'MATURE',
  'lastDate': _iso(_daysFromToday(dueIn - 7)),
  'firstDate': _iso(_daysFromToday(-400)),
  'accountId': 'acc',
  'kind': kind,
  'lastAmountConverted': amount,
});

/// A monthly stream last charged [paidAgo] days ago.
RecurringStream monthly(
  String id,
  String name,
  double amount, {
  required int paidAgo,
  String kind = 'SUBSCRIPTION',
  String? category,
  double? totalSpent,
  int chargeCount = 0,
  int firstAgo = 430,
}) => RecurringStream.fromJson({
  'streamId': id,
  'merchantName': name,
  'description': name.toUpperCase(),
  'category': category,
  'frequency': 'MONTHLY',
  'lastAmount': amount,
  'averageAmount': amount,
  'isoCurrencyCode': 'USD',
  'isActive': true,
  'status': 'MATURE',
  'lastDate': _iso(_daysFromToday(-paidAgo)),
  'firstDate': _iso(_daysFromToday(-firstAgo)),
  'accountId': 'acc',
  'kind': kind,
  'totalSpent': totalSpent,
  'chargeCount': chargeCount,
  'lastAmountConverted': amount,
});

RecurringFetch<RecurringStreamsDto> ready(List<RecurringStream> streams) =>
    RecurringReady(
      RecurringStreamsDto(
        outflowStreams: streams,
        inflowStreams: const [],
        totalMonthlyOutflow: 0,
        currency: 'USD',
      ),
    );

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Widget app(
    Widget home,
    List<RecurringStream> streams, {
    Map<String, String> categories = const {},
    Map<String, List<Transaction>> txs = const {},
    Map<String, int> totals = const {},
    List<String>? loadMoreCalls,
  }) => ProviderScope(
    overrides: [
      recurringStreamsProvider.overrideWith((ref) async => ready(streams)),
      // One stream per test, so the override needn't tell streams apart.
      recurringStreamTransactionsProvider.overrideWith(() {
        final id = txs.keys.firstOrNull ?? '';
        return _FakeCharges(
          id,
          txs[id] ?? const [],
          totals[id] ?? (txs[id]?.length ?? 0),
          loadMoreCalls ?? [],
        );
      }),
      accountsProvider.overrideWith(_StubAccounts.new),
      categoryNamesProvider.overrideWithValue(categories),
      primaryCurrencyProvider.overrideWithValue('USD'),
    ],
    child: MaterialApp.router(
      theme: NafiaTheme.light,
      routerConfig: GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => home),
          GoRoute(
            path: '/recurring/:streamId',
            builder: (_, state) => Scaffold(
              body: Text('detail:${state.pathParameters['streamId']}'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget tab(
    List<RecurringStream> streams, {
    Map<String, String>? categories,
  }) =>
      app(const RecurringScreen(), streams, categories: categories ?? const {});

  Future<void> openAll(WidgetTester tester) async {
    // The header's sliding tab bar — the same control Wallet and Insights use.
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
  }

  group('RecurringScreen', () {
    final netflix = weekly('netflix', 'Netflix', 10.99, dueIn: 1);
    final spotify = weekly('spotify', 'Spotify', 9.99, dueIn: 3);
    final amazon = monthly('amazon', 'Amazon Prime', 14.49, paidAgo: 2);
    final gym = monthly('gym', 'Touchstone Climbing', 78.50, paidAgo: 15);
    final power = monthly(
      'power',
      'City Power',
      95.00,
      paidAgo: 10,
      kind: 'BILL',
    );

    testWidgets(
      'Upcoming lists what is due this week with its total, then what was already paid',
      (tester) async {
        await tester.pumpWidget(tab([netflix, spotify, amazon, gym, power]));
        await tester.pumpAndSettle();

        expect(find.text('DUE IN THE NEXT 7 DAYS'), findsOneWidget);
        // 10.99 + 9.99 — the headline, and again as the Subscriptions term.
        expect(find.text('\$20.98', findRichText: true), findsWidgets);
        expect(find.text('2'), findsOneWidget); // Charges

        expect(find.text('Netflix'), findsOneWidget);
        expect(find.text('Weekly · Due tomorrow'), findsOneWidget);
        expect(find.text('Weekly · Due in 3 days'), findsOneWidget);

        expect(find.text('ALREADY PAID THIS WEEK'), findsOneWidget);
        expect(find.text('Amazon Prime'), findsOneWidget);
        // Neither due nor recently paid → only on the All tab.
        expect(find.text('Touchstone Climbing'), findsNothing);
        expect(find.text('City Power'), findsNothing);
      },
    );

    testWidgets(
      'a weekly charge that is both paid and due is listed once, as due',
      (tester) async {
        await tester.pumpWidget(tab([netflix]));
        await tester.pumpAndSettle();

        expect(find.text('Netflix'), findsOneWidget);
        expect(find.text('ALREADY PAID THIS WEEK'), findsNothing);
      },
    );

    testWidgets('Upcoming says so when nothing is due', (tester) async {
      await tester.pumpWidget(tab([gym]));
      await tester.pumpAndSettle();

      expect(find.text('Nothing due in the next 7 days'), findsOneWidget);
    });

    testWidgets(
      'All splits subscriptions from bills & utilities, each with its monthly total',
      (tester) async {
        // A tall 1x surface (not just a tall physical size, which at the default
        // 3x ratio would squeeze the width to ~267dp) so the bills group, below
        // the fold of a normal phone, is built.
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(400, 2400);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(tab([netflix, spotify, amazon, gym, power]));
        await tester.pumpAndSettle();
        await openAll(tester);

        expect(find.text('ALL RECURRING CHARGES'), findsOneWidget);
        expect(find.text('Per year'), findsOneWidget);

        expect(find.text('4 SUBSCRIPTIONS'), findsOneWidget);
        expect(find.text('1 BILL & UTILITIES'), findsOneWidget);
        // Bills group: one $95 monthly charge.
        expect(find.text('\$95.00/mo'), findsOneWidget);

        expect(find.text('City Power'), findsOneWidget);
        expect(find.text('Touchstone Climbing'), findsOneWidget);
        // Status chips: due soon vs paid this cycle.
        expect(find.text('Due tomorrow'), findsOneWidget);
        expect(find.text('Due in 3d'), findsOneWidget);
        expect(find.text('Paid'), findsWidgets);
      },
    );

    testWidgets('each group lists its most expensive charge first', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 2400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(tab([netflix, amazon, spotify]));
      await tester.pumpAndSettle();
      await openAll(tester);

      expect(find.byKey(const ValueKey('recurring-sort')), findsNothing);
      // By monthly cost: weekly $10.99 (≈$47.62/mo), weekly $9.99 (≈$43.29/mo), then $14.49/mo.
      final order = [
        'Netflix',
        'Spotify',
        'Amazon Prime',
      ].map((n) => tester.getTopLeft(find.text(n)).dy).toList();
      expect(order, [...order]..sort());
    });

    testWidgets('a stream Plaid could not name falls back to its category', (
      tester,
    ) async {
      final nameless = RecurringStream.fromJson({
        'streamId': 'x',
        'merchantName': '',
        'description': '',
        'category': 'TRANSFER_OUT_ACCOUNT_TRANSFER',
        'frequency': 'MONTHLY',
        'lastAmount': 2078.5,
        'averageAmount': 2078.5,
        'isoCurrencyCode': 'USD',
        'isActive': true,
        'status': 'MATURE',
        'lastDate': _iso(_daysFromToday(-5)),
        'firstDate': _iso(_daysFromToday(-200)),
        'accountId': 'acc',
        'kind': 'BILL',
        'lastAmountConverted': 2078.5,
      });
      await tester.pumpWidget(
        tab(
          [nameless],
          categories: {'TRANSFER_OUT_ACCOUNT_TRANSFER': 'Transfers'},
        ),
      );
      await tester.pumpAndSettle();
      await openAll(tester);

      expect(find.text('Transfers'), findsOneWidget);
    });

    testWidgets(
      'an unconvertible foreign charge turns the totals into a dash',
      (tester) async {
        final foreign = RecurringStream.fromJson({
          'streamId': 'pkr',
          'merchantName': 'Local ISP',
          'description': 'ISP',
          'frequency': 'MONTHLY',
          'lastAmount': 5000.0,
          'averageAmount': 5000.0,
          'isoCurrencyCode': 'PKR',
          'isActive': true,
          'status': 'MATURE',
          'lastDate': _iso(_daysFromToday(-5)),
          'firstDate': _iso(_daysFromToday(-200)),
          'accountId': 'acc',
        });
        await tester.pumpWidget(tab([foreign]));
        await tester.pumpAndSettle();
        await openAll(tester);

        expect(find.textContaining('—', findRichText: true), findsWidgets);
      },
    );

    testWidgets('tapping a row opens its detail page', (tester) async {
      await tester.pumpWidget(tab([netflix]));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();

      expect(find.text('detail:netflix'), findsOneWidget);
    });
  });

  group('RecurringDetailScreen', () {
    Widget detail(
      String id,
      List<RecurringStream> streams, {
      Map<String, List<Transaction>> txs = const {},
      Map<String, int> totals = const {},
      List<String>? loadMoreCalls,
    }) => app(
      RecurringDetailScreen(streamId: id),
      streams,
      txs: txs,
      totals: totals,
      loadMoreCalls: loadMoreCalls,
    );

    Transaction charge(String id, DateTime date, double amount) => Transaction(
      id: id,
      accountExternalId: 'acc',
      title: 'Hulu',
      amount: amount,
      date: date,
      seen: true,
    );

    testWidgets('lists the transactions behind the stream, newest first', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 2400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        detail(
          'hulu',
          [monthly('hulu', 'Hulu', 17.99, paidAgo: 5, chargeCount: 2)],
          txs: {
            'hulu': [
              charge('t2', DateTime(2026, 9, 8), 17.99),
              charge('t1', DateTime(2026, 8, 8), 17.99),
            ],
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TRANSACTIONS (2)'), findsOneWidget);
      expect(find.text('Sep 8, 2026'), findsOneWidget);
      expect(find.text('Aug 8, 2026'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Sep 8, 2026')).dy,
        lessThan(tester.getTopLeft(find.text('Aug 8, 2026')).dy),
      );
    });

    testWidgets(
      'asks for the next page when scrolled near the end, not before',
      (tester) async {
        final calls = <String>[];
        final loaded = [
          for (var i = 0; i < 20; i++)
            charge('t$i', DateTime(2026, 9, 28).subtract(Duration(days: i)), 5),
        ];
        await tester.pumpWidget(
          detail(
            'hulu',
            [monthly('hulu', 'Hulu', 5, paidAgo: 5, chargeCount: 45)],
            txs: {'hulu': loaded},
            totals: {'hulu': 45},
            loadMoreCalls: calls,
          ),
        );
        await tester.pumpAndSettle();

        // The header counts the whole stream, not just what has loaded.
        expect(find.text('TRANSACTIONS (45)'), findsOneWidget);
        expect(
          calls,
          isEmpty,
          reason: 'nothing asked for until the user scrolls',
        );

        await tester.drag(find.byType(ListView), const Offset(0, -6000));
        await tester.pumpAndSettle();

        expect(calls, isNotEmpty);
      },
    );

    testWidgets(
      'shows no empty heading when there are no transactions on file',
      (tester) async {
        await tester.pumpWidget(
          detail('hulu', [monthly('hulu', 'Hulu', 17.99, paidAgo: 5)]),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('stream-transactions')), findsNothing);
        expect(find.textContaining('TRANSACTIONS'), findsNothing);
      },
    );

    testWidgets('shows tenure, spend so far and a paid status', (tester) async {
      final hulu = monthly(
        'hulu',
        'Hulu',
        17.99,
        paidAgo: 5,
        totalSpent: 430,
        chargeCount: 14,
        firstAgo: 430,
        category: 'ENTERTAINMENT_TV_AND_MOVIES',
      );
      await tester.pumpWidget(detail('hulu', [hulu]));
      await tester.pumpAndSettle();

      expect(find.text('Hulu'), findsWidgets);
      expect(find.text('1 yr 2 mo'), findsOneWidget);
      expect(find.textContaining('Since '), findsOneWidget);
      expect(find.text('\$430.00'), findsOneWidget);
      expect(find.text('Spent · 14 charges'), findsOneWidget);
      expect(find.text('Paid this cycle'), findsOneWidget);
    });

    testWidgets('spend is a dash — not \$0 — when Plaid listed no charges', (
      tester,
    ) async {
      await tester.pumpWidget(
        detail('hulu', [monthly('hulu', 'Hulu', 17.99, paidAgo: 3)]),
      );
      await tester.pumpAndSettle();

      expect(find.text('History unavailable'), findsOneWidget);
      expect(find.text('\$0.00'), findsNothing);
    });

    testWidgets('no longer offers any subscription management', (tester) async {
      await tester.pumpWidget(
        detail('hulu', [monthly('hulu', 'Hulu', 17.99, paidAgo: 3)]),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('MANAGE'), findsNothing);
      expect(find.textContaining('cancel', findRichText: true), findsNothing);
    });

    testWidgets('a due-soon charge says when, in the warning card', (
      tester,
    ) async {
      await tester.pumpWidget(
        detail('netflix', [weekly('netflix', 'Netflix', 10.99, dueIn: 1)]),
      );
      await tester.pumpAndSettle();

      expect(find.text('Due tomorrow'), findsOneWidget);
    });

    testWidgets(
      'a charge that stopped recurring says it is no longer tracked',
      (tester) async {
        await tester.pumpWidget(
          detail('gone', [weekly('a', 'A', 1, dueIn: 1)]),
        );
        await tester.pumpAndSettle();

        expect(find.text('This charge is no longer tracked'), findsOneWidget);
      },
    );
  });
}
