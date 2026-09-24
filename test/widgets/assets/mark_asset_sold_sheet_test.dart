import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/user_asset.dart';
import 'package:nafia/providers/asset_types_provider.dart';
import 'package:nafia/widgets/assets/mark_asset_sold_sheet.dart';

UserAsset _asset({
  AssetType type = AssetType.gold,
  double value = 500,
  String currency = 'USD',
  DateTime? purchaseDate,
}) => UserAsset(
  id: 'asset-1',
  assetType: type,
  value: value,
  purchaseDate: purchaseDate,
  createdAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
  updatedAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
  currency: currency,
  reportingCurrency: currency,
  reportingValue: value,
);

Future<MarkAssetSoldResult?> _openSheet(
  WidgetTester tester, {
  required UserAsset asset,
}) async {
  MarkAssetSoldResult? result;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [assetTypesProvider.overrideWith((ref) async => const [])],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showMarkAssetSoldSheet(context, asset: asset);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('defaults the sold value and currency to the asset\'s own', (
    tester,
  ) async {
    await _openSheet(tester, asset: _asset(value: 750, currency: 'GBP'));

    final field = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(field.controller!.text, '750.00');
    expect(find.text('GBP'), findsOneWidget);
  });

  testWidgets('submit disabled once the value is cleared to empty', (
    tester,
  ) async {
    await _openSheet(tester, asset: _asset());

    await tester.enterText(find.byType(TextFormField), '');
    await tester.pump();

    final button = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Mark as sold'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets(
    'submitting returns the entered value, currency and today\'s date',
    (tester) async {
      MarkAssetSoldResult? result;
      final asset = _asset(value: 500, currency: 'USD');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [assetTypesProvider.overrideWith((ref) async => const [])],
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showMarkAssetSoldSheet(
                      context,
                      asset: asset,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '600');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Mark as sold'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.soldValue, 600);
      expect(result!.soldCurrency, 'USD');
      final now = DateTime.now();
      expect(result!.disposedOn.year, now.year);
      expect(result!.disposedOn.month, now.month);
      expect(result!.disposedOn.day, now.day);
    },
  );
}
