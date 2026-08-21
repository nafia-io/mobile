import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction_filter.dart';
import 'package:nafia/utils/transaction_page_size.dart';

void main() {
  group('transactionPageSizeForScreenHeight', () {
    test('scales with screen height', () {
      final small = transactionPageSizeForScreenHeight(600);
      final large = transactionPageSizeForScreenHeight(1200);
      expect(large, greaterThan(small));
    });

    test('never returns less than kTransactionPageSize', () {
      expect(
        transactionPageSizeForScreenHeight(1),
        kTransactionPageSize,
      );
    });

    test('never returns more than kMaxTransactionPageSize', () {
      expect(
        transactionPageSizeForScreenHeight(100000),
        kMaxTransactionPageSize,
      );
    });

    test('covers roughly two screens of rows for a typical phone height', () {
      const screenHeight = 850.0;
      final result = transactionPageSizeForScreenHeight(screenHeight);
      final expected =
          (2 * screenHeight / kEstimatedTransactionRowHeight).ceil();
      expect(result, expected);
    });
  });
}
