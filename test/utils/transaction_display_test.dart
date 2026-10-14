import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/utils/transaction_display.dart';

Transaction _tx({String? categoryId, String? category}) => Transaction(
  id: 't1',
  accountExternalId: 'a1',
  title: 'Microsoft',
  amount: 153.24,
  date: DateTime(2026, 8, 20),
  category: category,
  categoryId: categoryId,
);

Transaction _txWithCurrency({
  String? isoCurrencyCode,
  String? reportingCurrency,
  double? reportingAmount,
}) => Transaction(
  id: 't-curr',
  accountExternalId: 'a1',
  title: 'Tesco',
  amount: 42.5,
  date: DateTime(2026, 8, 20),
  isoCurrencyCode: isoCurrencyCode,
  reportingCurrency: reportingCurrency,
  reportingAmount: reportingAmount,
);

void main() {
  test('shows the description when it differs from the merchant', () {
    expect(
      shouldShowDescription('Starbucks', 'SQ *STARBUCKS 4412 LONDON'),
      isTrue,
    );
  });

  test('hides the description when it exactly matches the merchant', () {
    expect(shouldShowDescription('Starbucks', 'Starbucks'), isFalse);
  });

  test(
    'hides the description when it matches case-insensitively and trimmed',
    () {
      expect(shouldShowDescription('Starbucks', '  STARBUCKS  '), isFalse);
    },
  );

  test('hides a null description', () {
    expect(shouldShowDescription('Starbucks', null), isFalse);
  });

  test('hides an empty or whitespace-only description', () {
    expect(shouldShowDescription('Starbucks', ''), isFalse);
    expect(shouldShowDescription('Starbucks', '   '), isFalse);
  });

  group('resolveCategoryDisplayName', () {
    const categories = [
      Category(id: 'entertainment', name: 'Fun & Games'),
      Category(id: 'groceries', name: 'Groceries'),
    ];

    test(
      'resolves the live name by categoryId, ignoring the stale snapshot',
      () {
        final tx = _tx(categoryId: 'entertainment', category: 'Entertainment');
        expect(resolveCategoryDisplayName(categories, tx), 'Fun & Games');
      },
    );

    test('falls back to the snapshot string when categoryId is null', () {
      final tx = _tx(categoryId: null, category: 'Entertainment');
      expect(resolveCategoryDisplayName(categories, tx), 'Entertainment');
    });

    test(
      'falls back to the snapshot string when the id no longer resolves',
      () {
        final tx = _tx(categoryId: 'deleted_id', category: 'Entertainment');
        expect(resolveCategoryDisplayName(categories, tx), 'Entertainment');
      },
    );

    test('maps a raw Plaid code to a friendly name via codeNames before the '
        'raw string leaks to the UI', () {
      final tx = _tx(
        categoryId: null,
        category: 'TRANSFER_OUT_TRANSFER_OUT_FROM_APPS',
      );
      expect(
        resolveCategoryDisplayName(
          categories,
          tx,
          codeNames: const {'TRANSFER_OUT_TRANSFER_OUT_FROM_APPS': 'Transfers'},
        ),
        'Transfers',
      );
    });

    test('still shows the raw string when codeNames has not loaded yet '
        '(cold start before /auth/me)', () {
      final tx = _tx(
        categoryId: null,
        category: 'TRANSFER_OUT_TRANSFER_OUT_FROM_APPS',
      );
      expect(
        resolveCategoryDisplayName(categories, tx, codeNames: const {}),
        'TRANSFER_OUT_TRANSFER_OUT_FROM_APPS',
      );
    });

    test('a resolved categoryId always wins over codeNames', () {
      final tx = _tx(categoryId: 'entertainment', category: 'RAW_CODE');
      expect(
        resolveCategoryDisplayName(
          categories,
          tx,
          codeNames: const {'RAW_CODE': 'Should Not Win'},
        ),
        'Fun & Games',
      );
    });
  });

  group('approxReportingAmountLabel', () {
    test(
      'nothing to show when the server never inlined a reporting currency',
      () {
        // An older server, or a list row (which never carries either field).
        final tx = _txWithCurrency(
          isoCurrencyCode: 'GBP',
          reportingCurrency: null,
        );
        expect(approxReportingAmountLabel(tx), isNull);
      },
    );

    test(
      'nothing to show when the transaction is already in the reporting currency',
      () {
        final tx = _txWithCurrency(
          isoCurrencyCode: 'GBP',
          reportingCurrency: 'GBP',
          reportingAmount: 42.5,
        );
        expect(approxReportingAmountLabel(tx), isNull);
      },
    );

    test('the comparison is case-insensitive', () {
      final tx = _txWithCurrency(
        isoCurrencyCode: 'gbp',
        reportingCurrency: 'GBP',
        reportingAmount: 42.5,
      );
      expect(approxReportingAmountLabel(tx), isNull);
    });

    test('shows the converted amount when the currencies genuinely differ', () {
      final tx = _txWithCurrency(
        isoCurrencyCode: 'GBP',
        reportingCurrency: 'USD',
        reportingAmount: 53.13,
      );
      expect(approxReportingAmountLabel(tx), '≈ \$53.13');
    });

    test('always shows a positive magnitude, income or expense alike', () {
      // amount/reportingAmount carry Plaid's raw sign (positive = expense);
      // the approximation is a plain "how much", not a second +/− indicator
      // duplicating the signed figure already shown above it.
      final tx = Transaction(
        id: 't-income',
        accountExternalId: 'a1',
        title: 'Payroll',
        amount: -200.0,
        date: DateTime(2026, 8, 20),
        isoCurrencyCode: 'GBP',
        reportingCurrency: 'USD',
        reportingAmount: -250.0,
      );
      expect(approxReportingAmountLabel(tx), '≈ \$250.00');
    });

    /// A null `isoCurrencyCode` means USD (Plaid's convention) — this is the
    /// case a naive `code != null && code != reportingCurrency` check (the
    /// pattern `_LinkedTxAmount` uses for goal-linked spends, where null means
    /// something different — "already the reporting currency") would get
    /// wrong for a bank transaction: it would report "same currency" and hide
    /// the line even when the reporting currency is genuinely something else.
    test(
      'a null isoCurrencyCode is resolved to USD before comparing, never skipped',
      () {
        final tx = _txWithCurrency(
          isoCurrencyCode: null,
          reportingCurrency: 'GBP',
          reportingAmount: 34.0,
        );
        expect(approxReportingAmountLabel(tx), isNotNull);
      },
    );

    test(
      'a null isoCurrencyCode against a USD reporting currency shows nothing',
      () {
        final tx = _txWithCurrency(
          isoCurrencyCode: null,
          reportingCurrency: 'USD',
          reportingAmount: 42.5,
        );
        expect(approxReportingAmountLabel(tx), isNull);
      },
    );

    test(
      'an unconvertible currency reads "rate unavailable" rather than hiding',
      () {
        final tx = _txWithCurrency(
          isoCurrencyCode: 'PKR',
          reportingCurrency: 'USD',
          reportingAmount: null,
        );
        expect(approxReportingAmountLabel(tx), 'rate unavailable');
      },
    );
  });

  group('merchantLogoUrl', () {
    test('keeps a real merchant logo', () {
      expect(
        merchantLogoUrl('https://logo.clearbit.com/starbucks.com'),
        'https://logo.clearbit.com/starbucks.com',
      );
    });

    test("drops Plaid's generic category disc — we ship our own icons", () {
      expect(
        merchantLogoUrl(
          'https://plaid-category-icons.plaid.com/PFC_TRANSPORTATION.png',
        ),
        isNull,
      );
    });

    test('treats null and blank as no logo', () {
      expect(merchantLogoUrl(null), isNull);
      expect(merchantLogoUrl('  '), isNull);
    });
  });
}
