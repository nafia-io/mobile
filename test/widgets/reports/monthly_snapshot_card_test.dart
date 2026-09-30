import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/monthly_snapshot.dart';
import 'package:nafia/widgets/reports/charts/allocation_section.dart';
import 'package:nafia/widgets/reports/monthly_snapshot_card.dart';

MonthlySummaryData _month({
  double income = 363,
  double expenses = 544,
  double netFlow = -181,
  double sadaqah = 150,
  bool incomplete = false,
  int month = 9,
}) => MonthlySummaryData(
  year: 2026,
  month: month,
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

  group('delta captions', () {
    testWidgets('each percentage names the month it is measured against', (
      tester,
    ) async {
      await _pump(
        tester,
        MonthlySnapshot(
          current: _month(
            income: 300,
            expenses: 500,
            netFlow: -200,
            sadaqah: 100,
          ),
          previous: _month(
            income: 100,
            expenses: 400,
            netFlow: -300,
            sadaqah: 100,
            month: 8,
          ),
          currency: 'INR',
        ),
      );

      expect(find.text('+200% vs Aug'), findsOneWidget); // income
      expect(find.text('+25% vs Aug'), findsOneWidget); // spent
      expect(find.text('+0% vs Aug'), findsOneWidget); // sadaqah
      expect(find.textContaining(' vs Aug'), findsNWidgets(4));
    });

    testWidgets('a January month compares against December', (tester) async {
      await _pump(
        tester,
        MonthlySnapshot(
          current: _month(month: 1),
          previous: MonthlySummaryData(
            year: 2025,
            month: 12,
            income: 100,
            expenses: 100,
            netFlow: 0,
            sadaqah: 10,
          ),
          currency: 'INR',
        ),
      );

      expect(find.textContaining(' vs Dec'), findsWidgets);
    });

    testWidgets('a month with nothing to compare against just says New', (
      tester,
    ) async {
      await _pump(
        tester,
        MonthlySnapshot(
          current: _month(),
          previous: _month(
            income: 0,
            expenses: 0,
            netFlow: 0,
            sadaqah: 0,
            month: 8,
          ),
          currency: 'INR',
        ),
      );

      expect(find.text('New'), findsWidgets);
      expect(find.textContaining(' vs '), findsNothing);
    });

    testWidgets('the caption never widens past its tile at large text scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.6),
            ),
            child: Scaffold(
              body: MonthlySnapshotCard(
                snapshot: MonthlySnapshot(
                  current: _month(income: 1000, expenses: 5000),
                  previous: _month(income: 100, expenses: 100, month: 8),
                  currency: 'INR',
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('allocation key dots', () {
    testWidgets('Spent and Sadaqah carry their bar segment colour', (
      tester,
    ) async {
      await _pump(
        tester,
        MonthlySnapshot(current: _month(), previous: _month(), currency: 'INR'),
      );

      Color dotColor(String label) {
        final dot = tester.widget<Container>(
          find.byKey(ValueKey('allocation-key-$label')),
        );
        return (dot.decoration! as BoxDecoration).color!;
      }

      expect(dotColor('Spent'), AllocationColors.expenses);
      expect(dotColor('Sadaqah'), AllocationColors.sadaqah);
    });

    testWidgets('Income has no segment, so never a dot', (tester) async {
      await _pump(
        tester,
        MonthlySnapshot(
          current: _month(income: 1000, expenses: 400, netFlow: 600),
          previous: _month(),
          currency: 'INR',
        ),
      );

      expect(find.byKey(const ValueKey('allocation-key-Income')), findsNothing);
    });

    testWidgets('Net saved carries the Saved segment\'s green when it saved', (
      tester,
    ) async {
      await _pump(
        tester,
        MonthlySnapshot(
          current: _month(income: 1000, expenses: 400, netFlow: 600),
          previous: _month(),
          currency: 'INR',
        ),
      );

      final dot = tester.widget<Container>(
        find.byKey(const ValueKey('allocation-key-Net saved')),
      );
      expect((dot.decoration! as BoxDecoration).color, NafiaColors.positive);
    });

    testWidgets('an overspent month has no Saved segment, so Net saved has no '
        'dot', (tester) async {
      await _pump(
        tester,
        MonthlySnapshot(current: _month(), previous: _month(), currency: 'INR'),
      );

      expect(
        find.byKey(const ValueKey('allocation-key-Net saved')),
        findsNothing,
      );
    });

    testWidgets('the Net saved dot never moves its label off the tile centre', (
      tester,
    ) async {
      await _pump(
        tester,
        MonthlySnapshot(
          current: _month(income: 1000, expenses: 400, netFlow: 600),
          previous: _month(),
          currency: 'INR',
        ),
      );

      expect(
        tester.getCenter(find.text('Net saved')).dx,
        closeTo(tester.getCenter(find.text('₹600')).dx, 0.01),
      );
    });

    testWidgets('a dot never moves its label off the tile centre', (
      tester,
    ) async {
      // The whole point of putting the key on the label: it must not shift
      // anything. Each label is centred in its tile, so it should sit on the
      // same vertical axis as the amount beneath it, dot or no dot.
      await _pump(
        tester,
        MonthlySnapshot(current: _month(), previous: _month(), currency: 'INR'),
      );

      for (final entry in {
        'Spent': '₹544',
        'Sadaqah': '₹150',
        'Income': '₹363',
      }.entries) {
        expect(
          tester.getCenter(find.text(entry.key)).dx,
          closeTo(tester.getCenter(find.text(entry.value)).dx, 0.01),
          reason: '${entry.key} label drifted off its tile centre',
        );
      }
    });

    testWidgets('the skeleton\'s labels sit exactly where the real ones do', (
      tester,
    ) async {
      await _pump(
        tester,
        MonthlySnapshot(current: _month(), previous: _month(), currency: 'INR'),
      );
      final real = {
        for (final l in ['Income', 'Spent', 'Net saved', 'Sadaqah'])
          l: tester.getCenter(find.text(l)),
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(child: MonthlySnapshotCardSkeleton()),
          ),
        ),
      );

      for (final l in real.keys) {
        expect(tester.getCenter(find.text(l)), real[l], reason: l);
      }
    });
  });
}
