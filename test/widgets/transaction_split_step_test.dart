import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/transaction_kind_sheet.dart';

Transaction _tx(
  String id,
  double amount, {
  String title = 'Row',
  TransactionKind kind = TransactionKind.normal,
  double? splitShare,
  List<Transaction> splitPayments = const [],
  String? counterpartId,
  double refunded = 0,
}) {
  final t = Transaction(
    id: id,
    accountExternalId: 'acc-1',
    title: title,
    amount: amount,
    date: DateTime(2026, 9, 10),
    kind: kind,
    kindManual: kind != TransactionKind.normal,
    counterpartExternalId: counterpartId,
    splitShare: splitShare,
    splitPayments: splitPayments,
  );
  return refunded > 0 ? t.withRefunded(refunded) : t;
}

typedef _Query = ({String? query, bool widen});

/// Opens the sheet for [tx]; [candidates] answers the split step's loader and
/// every call it makes is recorded in `asked`.
Future<
  ({KindChoice? Function() result, bool Function() closed, List<_Query> asked})
>
_open(
  WidgetTester tester,
  Transaction tx, {
  List<Transaction> candidates = const [],
  List<Transaction> Function(String? query, bool widen)? answer,
}) async {
  KindChoice? result;
  var done = false;
  final asked = <_Query>[];
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showTransactionKindSheet(
                    context,
                    tx,
                    loadCandidates: (kind) async => const [],
                    loadSplitCandidates: ({query, widen = false}) async {
                      asked.add((query: query, widen: widen));
                      return answer?.call(query, widen) ?? candidates;
                    },
                  );
                  done = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (result: () => done ? result : null, closed: () => done, asked: asked);
}

void main() {
  Transaction friend(
    String id,
    double amount, {
    String title = 'Venmo from Sam',
  }) => _tx(id, amount, title: title);

  Future<void> openSplitStep(WidgetTester tester) async {
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
  }

  /// The sheet scrolls; a row below the fold has to be brought up before a tap lands.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> typeShare(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const ValueKey('split-share-field')),
      text,
    );
    await tester.pumpAndSettle();
  }

  /// What the share field shows: typed, or filled in from the ticked credits.
  String shown(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const ValueKey('split-share-field')))
      .controller!
      .text;

  Finder saveButton() => find.byKey(const ValueKey('split-save'));

  bool saveEnabled(WidgetTester tester) =>
      tester.widget<ElevatedButton>(saveButton()).onPressed != null;

  group('when Split is offered', () {
    testWidgets('a purchase can be split; a credit cannot', (tester) async {
      await _open(tester, _tx('buy', 90));
      expect(find.text('Split'), findsOneWidget);
    });

    testWidgets('money coming in has no Split', (tester) async {
      await _open(tester, _tx('back', -30));
      expect(find.text('Split'), findsNothing);
    });

    testWidgets('a purchase that has been refunded is not offered it', (
      tester,
    ) async {
      await _open(tester, _tx('buy', 90, refunded: 20));
      expect(find.text('Split'), findsNothing);
    });

    testWidgets(
      'a credit already counted as a split payment says so, and keeps it',
      (tester) async {
        final h = await _open(
          tester,
          _tx(
            'venmo',
            -30,
            kind: TransactionKind.splitPayment,
            counterpartId: 'dinner',
          ),
        );
        expect(find.text('Split payment'), findsOneWidget);
        await tester.tap(find.text('Split payment'));
        await tester.pumpAndSettle();
        expect(h.closed(), isTrue);
        expect(
          h.result(),
          isNull,
          reason: 'it is changed through the purchase',
        );
      },
    );
  });

  group('your share', () {
    testWidgets('starts as the whole amount, and nothing can be saved yet', (
      tester,
    ) async {
      await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);
      expect(shown(tester), isEmpty, reason: 'nothing said yet');
      expect(find.text(r'Nobody else yet'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
    });

    testWidgets('typing a share updates the tally and saves as that share', (
      tester,
    ) async {
      final h = await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);

      await typeShare(tester, '30');
      expect(shown(tester), '30');
      expect(find.text(r'Others covered $60.00'), findsOneWidget);

      await tester.tap(saveButton());
      await tester.pumpAndSettle();
      final choice = h.result()!;
      expect(choice.kind, TransactionKind.split);
      expect(choice.splitShare, 30);
      expect(choice.splitPayments, isEmpty);
    });

    testWidgets('a share above what was paid is refused where it is typed', (
      tester,
    ) async {
      await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);

      await typeShare(tester, '90.01');

      expect(find.text(r'Can’t be more than $90.00'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);

      await typeShare(tester, '90');
      expect(saveEnabled(tester), isTrue, reason: 'all of it is allowed');
    });

    testWidgets('a comma works as the decimal mark', (tester) async {
      await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);
      await typeShare(tester, '12,5');
      expect(find.text(r'Others covered $77.50'), findsOneWidget);
    });

    testWidgets('"Split 3 ways" fills in a third', (tester) async {
      await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);
      await tester.tap(find.byKey(const ValueKey('split-ways-3')));
      await tester.pumpAndSettle();
      expect(shown(tester), '30.00');
      expect(saveEnabled(tester), isTrue);
    });

    testWidgets(
      'an existing split opens with its entered share, and only a change saves',
      (tester) async {
        await _open(
          tester,
          _tx('dinner', 90, kind: TransactionKind.split, splitShare: 45),
        );
        await openSplitStep(tester);
        expect(shown(tester), '45.00');
        expect(saveEnabled(tester), isFalse);

        await typeShare(tester, '40');
        expect(saveEnabled(tester), isTrue);
      },
    );
  });

  group('connecting what others paid', () {
    testWidgets(
      'ticking a payment makes the share what is left of the purchase',
      (tester) async {
        final h = await _open(
          tester,
          _tx('dinner', 90),
          candidates: [
            friend('venmo', -30),
            friend('zelle', -20, title: 'Zelle from Jo'),
          ],
        );
        await openSplitStep(tester);

        await tapVisible(tester, find.text('Venmo from Sam'));
        expect(shown(tester), '60.00');
        await tapVisible(tester, find.text('Zelle from Jo'));
        expect(shown(tester), '40.00');
        expect(find.text(r'Others covered $50.00'), findsOneWidget);

        await tester.tap(saveButton());
        await tester.pumpAndSettle();
        final choice = h.result()!;
        expect(choice.splitPayments.map((t) => t.id), ['venmo', 'zelle']);
        expect(choice.splitShare, 40);
      },
    );

    testWidgets('a typed share and ticked payments replace one another', (
      tester,
    ) async {
      await _open(
        tester,
        _tx('dinner', 90),
        candidates: [friend('venmo', -30)],
      );
      await openSplitStep(tester);

      await typeShare(tester, '50');
      await tapVisible(tester, find.text('Venmo from Sam'));
      expect(shown(tester), '60.00', reason: 'ticking replaced the typed 50');

      await typeShare(tester, '20');
      expect(
        find.text(r'Others covered $70.00'),
        findsOneWidget,
        reason: 'typing replaced the tick',
      );
      expect(find.text(r'More than what’s left'), findsNothing);
    });

    testWidgets('a payment that would pass what is left cannot be ticked', (
      tester,
    ) async {
      await _open(
        tester,
        _tx('dinner', 90),
        candidates: [
          friend('big', -70, title: 'Big one'),
          friend('also', -30, title: 'Also big'),
        ],
      );
      await openSplitStep(tester);

      await tapVisible(tester, find.text('Big one'));
      expect(find.text('More than what’s left'), findsOneWidget);
      await tapVisible(tester, find.text('Also big'));
      expect(shown(tester), '20.00', reason: 'the second was not taken');
    });

    testWidgets('payments already connected open ticked', (tester) async {
      final venmo = _tx(
        'venmo',
        -30,
        title: 'Venmo from Sam',
        kind: TransactionKind.splitPayment,
        counterpartId: 'dinner',
      );
      await _open(
        tester,
        _tx(
          'dinner',
          90,
          kind: TransactionKind.split,
          splitShare: 60,
          splitPayments: [venmo],
        ),
        candidates: [venmo],
      );
      await openSplitStep(tester);
      expect(shown(tester), '60.00');
      expect(saveEnabled(tester), isFalse, reason: 'nothing has changed');
    });

    testWidgets(
      'a seed that did not know its payments learns them from the candidates',
      (tester) async {
        final venmo = _tx(
          'venmo',
          -30,
          title: 'Venmo from Sam',
          kind: TransactionKind.splitPayment,
          counterpartId: 'dinner',
        );
        // A list row: it knows the share (60) but not where it came from.
        await _open(
          tester,
          _tx('dinner', 90, kind: TransactionKind.split, splitShare: 60),
          candidates: [venmo],
        );
        await openSplitStep(tester);

        expect(find.text(r'Others covered $30.00'), findsOneWidget);
        expect(saveEnabled(tester), isFalse);
        await tapVisible(tester, find.text('Venmo from Sam'));
        expect(shown(tester), isEmpty, reason: 'unticked: nothing chosen');
      },
    );

    testWidgets('an empty window says so', (tester) async {
      await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);
      expect(
        find.text('No payments on file around this purchase.'),
        findsOneWidget,
      );
    });
  });

  group('finding the payment', () {
    testWidgets('typing in the search asks the server, after a pause', (
      tester,
    ) async {
      final h = await _open(
        tester,
        _tx('dinner', 90),
        answer: (q, w) => q == 'cash app'
            ? [friend('cash', -25, title: 'Cash App from Jo')]
            : const [],
      );
      await openSplitStep(tester);
      expect(h.asked.single, (query: null, widen: false));

      await tester.enterText(
        find.byKey(const ValueKey('split-search-field')),
        'cash app',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.asked, hasLength(1), reason: 'not on every keystroke');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(h.asked.last, (query: 'cash app', widen: false));
      expect(find.text('Cash App from Jo'), findsOneWidget);
    });

    testWidgets('a search that finds nothing names what was searched', (
      tester,
    ) async {
      await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);
      await tester.enterText(
        find.byKey(const ValueKey('split-search-field')),
        'zzz',
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches “zzz”.'), findsOneWidget);
    });

    testWidgets('"Look further" widens once, then goes away', (tester) async {
      final h = await _open(tester, _tx('dinner', 90));
      await openSplitStep(tester);

      await tapVisible(
        tester,
        find.byKey(const ValueKey('split-look-further')),
      );

      expect(h.asked.last, (query: null, widen: true));
      expect(find.byKey(const ValueKey('split-look-further')), findsNothing);
    });

    testWidgets(
      'a payment already ticked stays on screen through a search that does not return it',
      (tester) async {
        await _open(
          tester,
          _tx('dinner', 90),
          answer: (q, w) => q == null ? [friend('venmo', -30)] : const [],
        );
        await openSplitStep(tester);
        await tapVisible(tester, find.text('Venmo from Sam'));

        await tester.enterText(
          find.byKey(const ValueKey('split-search-field')),
          'other',
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(find.text('Venmo from Sam'), findsOneWidget);
        expect(shown(tester), '60.00');
      },
    );
  });
}
