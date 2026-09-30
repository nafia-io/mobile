import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/roundups/allocation_slider.dart';

AllocationEntry _entry(int fundId, double percent) => AllocationEntry(
  fundId: fundId,
  label: 'Fund $fundId',
  percent: percent,
  color: kAllocationColors[fundId % kAllocationColors.length],
);

void main() {
  group('AllocationMath.unallocated / isFullyAllocated', () {
    test('is zero when entries already sum to 100', () {
      final entries = [_entry(1, 40), _entry(2, 60)];
      expect(AllocationMath.unallocated(entries), 0);
      expect(AllocationMath.isFullyAllocated(entries), isTrue);
    });

    test('reports the gap when entries sum to less than 100', () {
      final entries = [_entry(1, 40), _entry(2, 30)];
      expect(AllocationMath.unallocated(entries), 30);
      expect(AllocationMath.isFullyAllocated(entries), isFalse);
    });

    test('is fully unallocated for an empty list', () {
      expect(AllocationMath.unallocated([]), 100);
    });
  });

  group('AllocationMath.adjustSingle', () {
    test(
      'increasing a fund draws only from the unallocated pool, leaving the other fund untouched',
      () {
        final entries = [_entry(1, 40), _entry(2, 30)]; // 30 unallocated
        final result = AllocationMath.adjustSingle(entries, 1, 60);

        expect(result[0].percent, 60);
        expect(result[1].percent, 30); // untouched
        expect(AllocationMath.unallocated(result), 10);
      },
    );

    test(
      'decreasing a fund grows the unallocated pool instead of feeding another fund',
      () {
        final entries = [_entry(1, 50), _entry(2, 50)];
        final result = AllocationMath.adjustSingle(entries, 1, 20);

        expect(result[0].percent, 20);
        expect(result[1].percent, 50); // untouched
        expect(AllocationMath.unallocated(result), 30);
      },
    );

    test('clamps at 0 instead of going negative', () {
      final entries = [_entry(1, 50), _entry(2, 50)];
      final result = AllocationMath.adjustSingle(entries, 1, -20);

      expect(result[0].percent, 0);
    });

    test(
      'clamps at what the unallocated pool can cover, never taking from another fund',
      () {
        final entries = [_entry(1, 20), _entry(2, 50)]; // 30 unallocated
        final result = AllocationMath.adjustSingle(entries, 1, 90);

        expect(result[0].percent, 50); // 20 + 30 unallocated, capped there
        expect(result[1].percent, 50); // untouched
      },
    );

    test('a three-way adjustment only ever touches the dragged fund', () {
      final entries = [
        _entry(1, 34),
        _entry(2, 33),
        _entry(3, 33),
      ]; // fully allocated
      final result = AllocationMath.adjustSingle(entries, 2, 20);

      expect(result[0].percent, 34); // untouched
      expect(result[1].percent, 20);
      expect(result[2].percent, 33); // untouched
      expect(AllocationMath.unallocated(result), 13);
    });
  });

  group('AllocationMath.remove', () {
    test(
      'drops the entry without redistributing its share — it becomes unallocated',
      () {
        final entries = [_entry(1, 50), _entry(2, 30), _entry(3, 20)];
        final result = AllocationMath.remove(entries, 1);

        expect(result.map((e) => e.fundId).toList(), [2, 3]);
        expect(
          result.firstWhere((e) => e.fundId == 2).percent,
          30,
        ); // untouched
        expect(
          result.firstWhere((e) => e.fundId == 3).percent,
          20,
        ); // untouched
        expect(AllocationMath.unallocated(result), 50);
      },
    );
  });

  group('AllocationMath.addWithEqualSplit', () {
    test(
      'rebalances two existing funds and a new one to an even three-way split',
      () {
        final entries = [_entry(1, 60), _entry(2, 40)];
        final result = AllocationMath.addWithEqualSplit(entries, _entry(3, 0));

        expect(result.length, 3);
        for (final e in result) {
          expect(e.percent, closeTo(100 / 3, 0.01));
        }
        expect(
          result.fold<double>(0, (sum, e) => sum + e.percent),
          closeTo(100, 0.001),
        );
      },
    );

    test('splits a first fund at 100 percent when adding a second', () {
      final result = AllocationMath.addWithEqualSplit([
        _entry(1, 100),
      ], _entry(2, 0));

      expect(result[0].percent, 50);
      expect(result[1].percent, 50);
    });
  });
}
