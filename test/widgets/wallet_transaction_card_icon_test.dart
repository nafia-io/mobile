import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/category_icon_provider.dart';
import 'package:nafia/services/category_icon_cache.dart';
import 'package:nafia/widgets/category_glyph.dart';
import 'package:nafia/widgets/skeleton_text.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

const _svg =
    '<svg width="24" height="24" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M2 2h20v20H2z" fill="currentColor"/></svg>';

class _FakeCache extends CategoryIconCache {
  final held = <String, String>{};
  final pending = <String, Completer<String?>>{};

  @override
  String? peek(String id) => held[id];

  @override
  Future<String?> load(String id) => (pending[id] ??= Completer()).future;
}

class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState();
}

/// What a row's plate holds, in order of preference: the merchant's own logo,
/// then this subcategory's icon from the server, then the Material glyph.
void main() {
  Transaction tx({
    String? iconUrl,
    String? subcategoryId = 'fuel',
    TransactionType? type,
  }) => Transaction(
    id: 'tx-icon-1',
    accountExternalId: 'acc-1',
    title: 'Petro-Canada',
    amount: 64.18,
    date: DateTime(2026, 9, 7),
    category: 'TRANSPORTATION_GAS',
    categoryIconUrl: iconUrl,
    subcategoryId: subcategoryId,
  );

  Future<_FakeCache> pump(
    WidgetTester tester,
    Transaction t, {
    _FakeCache? cache,
  }) async {
    final c = cache ?? _FakeCache();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoriesConfigProvider.overrideWith(() => _StubCategories()),
          categoryIconCacheProvider.overrideWithValue(c),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(body: WalletTransactionCard(tx: t)),
        ),
      ),
    );
    await tester.pump();
    return c;
  }

  testWidgets('a row with no merchant logo draws its subcategory icon', (
    tester,
  ) async {
    final cache = _FakeCache()..held['fuel'] = _svg;

    await pump(tester, tx(), cache: cache);

    expect(find.byType(CategoryGlyph), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets(
    'the merchant logo stays primary: our icon is not even asked for',
    (tester) async {
      final cache = await pump(
        tester,
        tx(iconUrl: 'https://logos.example/p.png'),
      );

      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(find.byType(CategoryGlyph), findsNothing);
      expect(cache.pending, isEmpty, reason: 'nothing was requested');
    },
  );

  testWidgets('Plaid\'s generic category disc counts as no logo', (
    tester,
  ) async {
    final cache = _FakeCache()..held['fuel'] = _svg;

    await pump(
      tester,
      tx(
        iconUrl:
            'https://plaid-category-icons.plaid.com/PFC_TRANSPORTATION.png',
      ),
      cache: cache,
    );

    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byType(CategoryGlyph), findsOneWidget);
  });

  testWidgets(
    'the row is on screen before its icon is: a skeleton holds the plate',
    (tester) async {
      final cache = await pump(tester, tx());

      // The transaction itself is all there while the icon is still on its way.
      expect(find.text('Petro-Canada'), findsOneWidget);
      expect(find.byType(SkeletonPulse), findsOneWidget);

      cache.pending['fuel']!.complete(_svg);
      await tester.pump();

      expect(find.byType(SkeletonPulse), findsNothing);
      expect(find.byType(SvgPicture), findsOneWidget);
    },
  );

  testWidgets('with no subcategory the plate keeps the Material glyph', (
    tester,
  ) async {
    await pump(tester, tx(subcategoryId: null));

    expect(find.byType(CategoryGlyph), findsNothing);
    expect(find.byType(Icon), findsWidgets);
  });

  testWidgets('and with no icon on the server, falls back to it as well', (
    tester,
  ) async {
    final cache = await pump(tester, tx());

    cache.pending['fuel']!.complete(null);
    await tester.pump();

    expect(find.byType(SkeletonPulse), findsNothing);
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byType(Icon), findsWidgets);
  });
}
