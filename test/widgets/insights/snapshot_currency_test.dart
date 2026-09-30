import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/monthly_snapshot.dart';
import 'package:nafia/widgets/reports/monthly_snapshot_card.dart';

MonthlySummaryData _month({
  double income = 363,
  double expenses = 544,
  double netFlow = -181,
  double sadaqah = 150,
  bool incomplete = false,
}) => MonthlySummaryData(
  year: 2026,
  month: 9,
  income: income,
  expenses: expenses,
  netFlow: netFlow,
  sadaqah: sadaqah,
  incomplete: incomplete,
);

Future<void> _pump(WidgetTester tester, MonthlySnapshot snapshot) =>
    tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MonthlySnapshotCard(snapshot: snapshot),
          ),
        ),
      ),
    );

void main() {
  testWidgets('the stat cards render in the reporting currency', (
    tester,
  ) async {
    // The screen used to format with `currencyFormatFor(null)`, i.e. USD for
    // everyone, regardless of what the server had converted into.
    await _pump(
      tester,
      MonthlySnapshot(current: _month(), previous: _month(), currency: 'INR'),
    );

    expect(find.textContaining('₹363'), findsOneWidget);
    expect(find.textContaining('₹544'), findsOneWidget);
    expect(find.textContaining(r'$363'), findsNothing);
  });

  testWidgets('an incomplete month blanks the figures and the deltas', (
    tester,
  ) async {
    // Short, not approximate — an understated number is worse than no number, and
    // a percentage change computed against one is worse still.
    await _pump(
      tester,
      MonthlySnapshot(
        current: _month(incomplete: true),
        previous: _month(),
        currency: 'INR',
      ),
    );

    expect(find.text('—'), findsNWidgets(4));
    expect(find.textContaining('₹363'), findsNothing);
    expect(find.textContaining('vs last mo.'), findsNothing);
  });
}
