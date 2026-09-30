import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/utils/category_icons.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// What the leading plate shows on `WalletTransactionCard`: a real merchant
/// logo when there is one, and otherwise the user's own category — never
/// Plaid's generic white category disc, which reads as a bright coin on the
/// dark theme and is the same picture for every row in a category.
class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(
    categories: [
      Category(
        id: 'groceries',
        name: 'Groceries',
        icon: 'shopping_basket',
        color: '#059669',
      ),
    ],
  );
}

void main() {
  const plaidDisc =
      'https://plaid-category-icons.plaid.com/PFC_FOOD_AND_DRINK_GROCERIES.png';
  const merchantLogo = 'https://plaid-merchant-logos.plaid.com/publix_1234.png';

  Transaction txWith({String? iconUrl}) => Transaction(
    id: 't-icon-1',
    accountExternalId: 'acc-1',
    title: 'Publix',
    amount: 43.14,
    date: DateTime(2026, 9, 7),
    category: 'Groceries',
    categoryId: 'groceries',
    categoryIconUrl: iconUrl,
  );

  Future<void> pump(WidgetTester tester, Transaction tx) => tester.pumpWidget(
    ProviderScope(
      overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
      child: MaterialApp(
        theme: NafiaTheme.dark,
        home: Scaffold(body: WalletTransactionCard(tx: tx)),
      ),
    ),
  );

  testWidgets(
    "Plaid's generic category disc is replaced by the user's own category icon",
    (tester) async {
      await pump(tester, txWith(iconUrl: plaidDisc));

      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byIcon(iconForSlug('shopping_basket')), findsOneWidget);
    },
  );

  testWidgets('a row with no icon at all gets the same category icon', (
    tester,
  ) async {
    await pump(tester, txWith());

    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byIcon(iconForSlug('shopping_basket')), findsOneWidget);
  });

  testWidgets('a real merchant logo is still shown as the logo', (
    tester,
  ) async {
    await pump(tester, txWith(iconUrl: merchantLogo));

    expect(find.byType(CachedNetworkImage), findsOneWidget);
  });
}
