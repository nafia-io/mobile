import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/user_asset.dart';
import 'package:nafia/providers/asset_types_provider.dart';
import 'package:nafia/widgets/assets/asset_type_picker_sheet.dart';

Future<AssetType?> _openSheet(
  WidgetTester tester, {
  required Future<List<AssetTypeOption>> Function() fetch,
}) async {
  AssetType? result;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [assetTypesProvider.overrideWith((ref) => fetch())],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showAssetTypePickerSheet(context);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // Not pumpAndSettle: the loading skeleton's tiles pulse via a repeating
  // AnimationController, which never "settles".
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return result;
}

void main() {
  testWidgets('shows a skeleton grid while the type catalog loads', (
    tester,
  ) async {
    final completer = Completer<List<AssetTypeOption>>();
    await _openSheet(tester, fetch: () => completer.future);

    // Loading: none of the real type labels are rendered yet.
    expect(find.text('Gold'), findsNothing);
    expect(find.text('What kind of asset?'), findsOneWidget);

    completer.complete(const [
      AssetTypeOption(
        type: AssetType.gold,
        sellable: true,
        longName: 'Gold',
        shortName: 'Gold',
      ),
    ]);
    await tester.pump();
    await tester.pump();

    expect(find.text('Gold'), findsOneWidget);
  });

  testWidgets(
    'renders every type the backend returns and tapping one pops it',
    (tester) async {
      AssetType? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            assetTypesProvider.overrideWith(
              (ref) async => const [
                AssetTypeOption(
                  type: AssetType.gold,
                  sellable: true,
                  longName: 'Gold',
                  shortName: 'Gold',
                ),
                AssetTypeOption(
                  type: AssetType.cashOnHand,
                  sellable: false,
                  longName: 'Cash on hand',
                  shortName: 'Cash on hand',
                ),
              ],
            ),
          ],
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showAssetTypePickerSheet(context);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Gold'), findsOneWidget);
      expect(find.text('Cash on hand'), findsOneWidget);

      await tester.tap(find.text('Gold'));
      await tester.pumpAndSettle();

      expect(result, AssetType.gold);
    },
  );

  testWidgets('shows a retry option when the catalog fails to load', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          assetTypesProvider.overrideWith((ref) {
            throw Exception('boom');
          }),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAssetTypePickerSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't load asset types."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
