import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/contribution_sheet.dart';

void main() {
  double? savedAmount;
  DateTime? savedOn;
  Object? failWith;

  setUp(() {
    savedAmount = null;
    savedOn = null;
    failWith = null;
  });

  Future<void> open(WidgetTester tester, {double remaining = 800}) async {
    tester.view.physicalSize = const Size(402, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showContributionSheet(
                context,
                title: 'Pay back Ahmed',
                paidLine: r'$400 paid of $1,200',
                currency: 'USD',
                remaining: remaining,
                accent: NafiaColors.brand,
                onSave: (amount, paidOn) async {
                  if (failWith != null) throw failWith!;
                  savedAmount = amount;
                  savedOn = paidOn;
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  bool saveEnabled(WidgetTester tester) => tester.widget<ElevatedButton>(find.byKey(const Key('contribution-save'))).onPressed != null;

  testWidgets('says where the debt stands, and asks how much and on what day, today by default', (tester) async {
    await open(tester);
    expect(find.text('Pay back Ahmed'), findsOneWidget);
    expect(find.text(r'$400 paid of $1,200'), findsOneWidget);
    expect(find.text('AMOUNT'), findsOneWidget);
    expect(find.text('PAID ON'), findsOneWidget);
    expect(find.text(r'$ '), findsOneWidget, reason: 'in the debt\'s currency');
    final n = DateTime.now();
    expect(find.textContaining('${n.year}'), findsWidgets, reason: 'the date shown is today');
  });

  testWidgets('cannot be saved without an amount, or with more than is still owed', (tester) async {
    await open(tester, remaining: 800);
    expect(saveEnabled(tester), isFalse);
    await tester.enterText(find.byKey(const Key('contribution-amount')), '900');
    await tester.pump();
    expect(saveEnabled(tester), isFalse);
    expect(find.textContaining(r'More than the $800.00 still owed'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('contribution-amount')), '800');
    await tester.pump();
    expect(saveEnabled(tester), isTrue, reason: 'exactly what is owed is fine');
    await tester.enterText(find.byKey(const Key('contribution-amount')), '0');
    await tester.pump();
    expect(saveEnabled(tester), isFalse);
  });

  testWidgets('saves the amount and the day, then closes', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('contribution-amount')), '250.50');
    await tester.pump();
    await tester.tap(find.byKey(const Key('contribution-save')));
    await tester.pumpAndSettle();
    expect(savedAmount, 250.5);
    final n = DateTime.now();
    expect(savedOn, DateTime(n.year, n.month, n.day));
    expect(find.text('Save contribution'), findsNothing, reason: 'the sheet is gone');
  });

  testWidgets('when saving fails it stays open and says so, ready to try again', (tester) async {
    failWith = Exception('offline');
    await open(tester);
    await tester.enterText(find.byKey(const Key('contribution-amount')), '100');
    await tester.pump();
    await tester.tap(find.byKey(const Key('contribution-save')));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save that. Try again.'), findsOneWidget);
    expect(find.text('Save contribution'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
    failWith = null;
    await tester.tap(find.byKey(const Key('contribution-save')));
    await tester.pumpAndSettle();
    expect(savedAmount, 100);
  });
}
