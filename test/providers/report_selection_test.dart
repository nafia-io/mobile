import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/insights_query.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/reports_provider.dart';

void main() {
  late ProviderContainer c;

  setUp(() {
    c = ProviderContainer();
    addTearDown(c.dispose);
    // Hold the selection providers open the way a mounted tab does; an unwatched
    // auto-dispose-free provider still rebuilds lazily, which would hide a missing reset.
    c.listen(reportSelectionProvider(ReportFlowType.expense), (_, _) {});
    c.listen(reportSelectionProvider(ReportFlowType.income), (_, _) {});
  });

  String? selection(ReportFlowType f) => c.read(reportSelectionProvider(f));

  test('starts with nothing selected', () {
    expect(selection(ReportFlowType.expense), isNull);
  });

  test('select sets it, and null clears it', () {
    final n = c.read(reportSelectionProvider(ReportFlowType.expense).notifier);
    n.select('groceries');
    expect(selection(ReportFlowType.expense), 'groceries');
    n.select(null);
    expect(selection(ReportFlowType.expense), isNull);
  });

  test('income and spending keep separate selections', () {
    c
        .read(reportSelectionProvider(ReportFlowType.expense).notifier)
        .select('rent');

    expect(selection(ReportFlowType.expense), 'rent');
    expect(selection(ReportFlowType.income), isNull);
  });

  test('a new month drops the selection', () {
    c
        .read(reportSelectionProvider(ReportFlowType.expense).notifier)
        .select('rent');

    c.read(selectedMonthProvider.notifier).setMonth(DateTime(2025, 1));

    expect(selection(ReportFlowType.expense), isNull);
  });

  test(
    'changing Display by drops the selection — the ids belong to another grouping',
    () {
      c
          .read(reportSelectionProvider(ReportFlowType.expense).notifier)
          .select('rent');

      c.read(reportQueryProvider.notifier).setGroupBy(ReportGroupBy.merchant);

      expect(selection(ReportFlowType.expense), isNull);
    },
  );

  test('changing the tag scope drops the selection', () {
    c
        .read(reportSelectionProvider(ReportFlowType.expense).notifier)
        .select('rent');

    c.read(reportQueryProvider.notifier).setTags(InsightsTagScope(['umrah']));

    expect(selection(ReportFlowType.expense), isNull);
  });

  test('a change that leaves the slices alone keeps it', () {
    c
        .read(reportSelectionProvider(ReportFlowType.expense).notifier)
        .select('rent');

    c.read(reportQueryProvider.notifier).setFlow(ReportFlowType.income);

    expect(selection(ReportFlowType.expense), 'rent');
  });

  group('the subcategory piece selection', () {
    const expense = ReportFlowType.expense;

    setUp(() {
      c.listen(reportPieceSelectionProvider(expense), (_, _) {});
      c.listen(reportPieceSelectionProvider(ReportFlowType.income), (_, _) {});
    });

    String? piece(ReportFlowType f) => c.read(reportPieceSelectionProvider(f));
    void selectSlice(String? id) =>
        c.read(reportSelectionProvider(expense).notifier).select(id);
    void selectPiece(String? id) =>
        c.read(reportPieceSelectionProvider(expense).notifier).select(id);

    test('starts with nothing selected; select sets it and null clears it', () {
      expect(piece(expense), isNull);
      selectPiece('fast_food');
      expect(piece(expense), 'fast_food');
      selectPiece(null);
      expect(piece(expense), isNull);
    });

    test('income and spending keep separate pieces', () {
      selectPiece('fast_food');

      expect(piece(ReportFlowType.income), isNull);
    });

    test(
      'moving to another slice drops it — a piece id belongs to one slice',
      () {
        selectSlice('dining');
        selectPiece('fast_food');

        selectSlice('groceries');

        expect(piece(expense), isNull);
      },
    );

    test('clearing the slice drops it', () {
      selectSlice('dining');
      selectPiece('fast_food');

      selectSlice(null);

      expect(piece(expense), isNull);
    });

    test('selecting the same slice again keeps it', () {
      selectSlice('dining');
      selectPiece('fast_food');

      selectSlice('dining');

      expect(piece(expense), 'fast_food');
    });

    test('a new month, another grouping or a new tag scope drops it', () {
      selectSlice('dining');
      selectPiece('fast_food');
      c.read(selectedMonthProvider.notifier).setMonth(DateTime(2025, 1));
      expect(piece(expense), isNull);

      selectPiece('fast_food');
      c.read(reportQueryProvider.notifier).setGroupBy(ReportGroupBy.merchant);
      expect(piece(expense), isNull);

      selectPiece('fast_food');
      c.read(reportQueryProvider.notifier).setTags(InsightsTagScope(['umrah']));
      expect(piece(expense), isNull);
    });
  });
}
