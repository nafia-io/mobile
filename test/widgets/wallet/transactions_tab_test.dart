import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/wallet/transactions_tab.dart';

void main() {
  group('shouldTriggerLoadMore', () {
    test('fires exactly at threshold items from the end', () {
      expect(
        shouldTriggerLoadMore(index: 15, totalItems: 20, threshold: 5),
        isTrue,
      );
    });

    test('does not fire before the threshold', () {
      expect(
        shouldTriggerLoadMore(index: 14, totalItems: 20, threshold: 5),
        isFalse,
      );
    });

    test('does not fire after the threshold (already past it)', () {
      expect(
        shouldTriggerLoadMore(index: 16, totalItems: 20, threshold: 5),
        isFalse,
      );
    });

    test('uses kLoadMoreItemThreshold as the default', () {
      final triggerIndex = 40 - kLoadMoreItemThreshold;
      expect(
        shouldTriggerLoadMore(index: triggerIndex, totalItems: 40),
        isTrue,
      );
    });

    test('never fires when the list is shorter than the threshold', () {
      for (var i = 0; i < 3; i++) {
        expect(
          shouldTriggerLoadMore(index: i, totalItems: 3, threshold: 5),
          isFalse,
        );
      }
    });
  });
}
