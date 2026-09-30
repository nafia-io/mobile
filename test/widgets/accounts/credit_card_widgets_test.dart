import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account_class.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/utils/credit_card_display.dart';
import 'package:nafia/widgets/accounts/credit_card_widgets.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  tester.view.physicalSize = const Size(400, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

ConnectionAccount _card({
  double? balance = 5020,
  double? available = 4980,
  double? limit = 10000,
  CreditCardDetails? details,
}) {
  return ConnectionAccount(
    externalId: 'acc-card',
    name: 'Plaid Business Credit Card',
    mask: '9999',
    accountClass: AccountClass.credit,
    isLiability: true,
    currentBalance: balance,
    availableBalance: available,
    creditLimit: limit,
    currencyCode: 'USD',
    creditDetails: details,
  );
}

void main() {
  group('CreditUtilizationBar', () {
    testWidgets('captions the bar so it says what is filling up', (
      tester,
    ) async {
      await _pump(
        tester,
        const CreditUtilizationBar(
          utilization: 0.502,
          balance: 5020,
          limit: 10000,
          currency: 'USD',
        ),
      );

      expect(find.textContaining('\$5,020.00 of \$10,000.00'), findsOneWidget);
      expect(find.text('50% used'), findsOneWidget);
    });
  });

  group('DueDatePill', () {
    testWidgets('draws nothing when there is no due date on file', (
      tester,
    ) async {
      await _pump(
        tester,
        const DueDatePill(info: CreditDueInfo(status: CreditDueStatus.unknown)),
      );

      expect(find.byType(Text), findsNothing);
    });

    testWidgets(
      'an overdue card gets the alarm icon, a scheduled one does not',
      (tester) async {
        await _pump(
          tester,
          const DueDatePill(
            info: CreditDueInfo(
              status: CreditDueStatus.overdue,
              label: 'Overdue',
            ),
          ),
        );
        expect(find.text('Overdue'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

        await _pump(
          tester,
          const DueDatePill(
            info: CreditDueInfo(
              status: CreditDueStatus.scheduled,
              label: 'Due Oct 12',
            ),
          ),
        );
        expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
        expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      },
    );
  });

  group('CreditCardDetailPanel', () {
    testWidgets('leads with owed, available and limit', (tester) async {
      await _pump(
        tester,
        CreditCardDetailPanel(account: _card(), now: DateTime(2026, 9, 15)),
      );

      expect(find.text('OWED'), findsOneWidget);
      expect(find.text('\$5,020.00'), findsOneWidget);
      expect(find.text('AVAILABLE'), findsOneWidget);
      expect(find.text('\$4,980.00'), findsOneWidget);
      expect(find.text('\$10,000.00'), findsOneWidget);
    });

    testWidgets(
      'a charge card with no preset limit says so, and draws no bar',
      (tester) async {
        await _pump(
          tester,
          CreditCardDetailPanel(
            account: _card(limit: null),
            now: DateTime(2026, 9, 15),
          ),
        );

        expect(find.text('No limit'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      },
    );

    testWidgets('shows the statement, due date, minimum and APR', (
      tester,
    ) async {
      await _pump(
        tester,
        CreditCardDetailPanel(
          account: _card(
            details: CreditCardDetails(
              lastStatementBalance: 820,
              nextPaymentDueDate: DateTime(2026, 9, 21),
              minimumPaymentAmount: 35,
              lastPaymentAmount: 100,
              lastPaymentDate: DateTime(2026, 8, 15),
              aprs: const [
                CreditCardApr(aprType: 'purchase_apr', aprPercentage: 18.24),
              ],
            ),
          ),
          now: DateTime(2026, 9, 15),
        ),
      );

      expect(find.text('Statement balance'), findsOneWidget);
      expect(find.text('\$820.00'), findsOneWidget);
      expect(find.text('Due in 6 days'), findsOneWidget);
      expect(find.text('\$35.00'), findsOneWidget);
      expect(find.textContaining('\$100.00 · Aug 15'), findsOneWidget);
      expect(find.text('Purchase APR'), findsOneWidget);
      expect(find.text('18.24%'), findsOneWidget);
    });

    testWidgets(
      'a row the issuer did not report is omitted, not rendered as an em dash',
      (tester) async {
        await _pump(
          tester,
          CreditCardDetailPanel(
            account: _card(
              details: const CreditCardDetails(lastStatementBalance: 820),
            ),
            now: DateTime(2026, 9, 15),
          ),
        );

        expect(find.text('Statement balance'), findsOneWidget);
        expect(find.text('Minimum payment'), findsNothing);
        expect(find.text('Last payment'), findsNothing);
        expect(find.text('Payment due'), findsNothing);
      },
    );

    testWidgets('interest charged is called out with what stops it', (
      tester,
    ) async {
      await _pump(
        tester,
        CreditCardDetailPanel(
          account: _card(
            details: const CreditCardDetails(
              lastStatementBalance: 820,
              aprs: [
                CreditCardApr(
                  aprType: 'purchase_apr',
                  aprPercentage: 18.24,
                  interestChargeAmount: 12.40,
                ),
                CreditCardApr(
                  aprType: 'cash_apr',
                  aprPercentage: 27.99,
                  interestChargeAmount: 3.60,
                ),
              ],
            ),
          ),
          now: DateTime(2026, 9, 15),
        ),
      );

      // Both tiers summed, and the one actionable sentence about avoiding it.
      expect(find.textContaining('Interest charged · \$16.00'), findsOneWidget);
      expect(find.textContaining('full statement balance'), findsOneWidget);
    });

    testWidgets('no interest charged means no callout at all', (tester) async {
      await _pump(
        tester,
        CreditCardDetailPanel(
          account: _card(
            details: const CreditCardDetails(
              lastStatementBalance: 820,
              aprs: [
                CreditCardApr(
                  aprType: 'purchase_apr',
                  aprPercentage: 18.24,
                  interestChargeAmount: 0,
                ),
              ],
            ),
          ),
          now: DateTime(2026, 9, 15),
        ),
      );

      expect(find.textContaining('Interest charged'), findsNothing);
    });
  });
}
