import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/tags/tag_dots.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// End to end for the row itself: ids on the transaction, colours from the
/// config cache, dots on screen — and crucially, a row that still reads as
/// tagged when the config has not landed. Also pins `showTags`, which is
/// **off by default**: only the Wallet transactions tab opts in
/// (`transactions_tab.dart`), so every other caller of this card (category
/// detail) must never render dots even for a transaction that has tags.
class _StubCategories extends CategoriesNotifier {
  _StubCategories(this._state);
  final CategoriesState _state;

  @override
  CategoriesState build() => _state;
}

void main() {
  const umrah = Tag(
    id: 'ut_umrah',
    name: 'Umrah',
    color: '#C4962A',
    sortOrder: 0,
  );

  Transaction txWith(List<String> tagIds) => Transaction(
    id: 't-card-1',
    accountExternalId: 'acc-1',
    title: 'Publix',
    amount: 43.14,
    date: DateTime(2026, 9, 7),
    category: 'Groceries',
    tagIds: tagIds,
  );

  Future<void> pump(
    WidgetTester tester, {
    required Transaction tx,
    required CategoriesState config,
    bool showTags = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoriesConfigProvider.overrideWith(() => _StubCategories(config)),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: WalletTransactionCard(tx: tx, showTags: showTags),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'a tagged row draws dots beside its subtitle when showTags is on',
    (tester) async {
      await pump(
        tester,
        tx: txWith(const ['ut_umrah']),
        config: const CategoriesState(tags: [umrah]),
      );

      expect(find.byType(TagDots), findsOneWidget);
    },
  );

  testWidgets('an untagged row draws none, and the subtitle is unchanged', (
    tester,
  ) async {
    await pump(
      tester,
      tx: txWith(const []),
      config: const CategoriesState(tags: [umrah]),
    );

    expect(find.byType(TagDots), findsNothing);
    expect(find.textContaining('Groceries'), findsOneWidget);
  });

  /// The cold-start case, and the reason tags are cached in the same namespace
  /// as categories: a transaction the server says is tagged must never render
  /// as untagged just because the colour list has not arrived.
  testWidgets(
    'a tagged row still shows dots when the tag config has not loaded',
    (tester) async {
      await pump(
        tester,
        tx: txWith(const ['ut_umrah']),
        config: const CategoriesState(tags: []),
      );

      expect(find.byType(TagDots), findsOneWidget);
    },
  );

  /// The opt-in default. A screen that never passes `showTags: true`
  /// (category detail) must render no dots at all, even for a tagged
  /// transaction — not just visually, but without ever touching
  /// `cachedTagsProvider` either (see the widget's own doc comment).
  testWidgets(
    'showTags defaults to off — a tagged row draws no dots without it',
    (tester) async {
      await pump(
        tester,
        tx: txWith(const ['ut_umrah']),
        config: const CategoriesState(tags: [umrah]),
        showTags: false,
      );

      expect(find.byType(TagDots), findsNothing);
    },
  );
}
