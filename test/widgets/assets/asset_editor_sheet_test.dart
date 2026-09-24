import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/user_asset.dart';
import 'package:nafia/providers/asset_types_provider.dart';
import 'package:nafia/providers/data_refresh.dart';
import 'package:nafia/providers/user_assets_provider.dart';
import 'package:nafia/widgets/assets/asset_editor_sheet.dart';

/// Serves create/update without hitting [ApiService] — records the args each
/// call was made with so tests can assert on them, and can be told to fail so
/// the sheet's error-toast path is exercised too.
class _FakeUserAssetsNotifier extends UserAssetsNotifier {
  final bool succeed;
  UserAsset? lastCreated;
  ({
    String id,
    AssetType assetType,
    String? label,
    double value,
    DateTime? purchaseDate,
  })?
  lastUpdate;

  _FakeUserAssetsNotifier({this.succeed = true});

  @override
  UserAssetsState build() =>
      const UserAssetsState(assets: [], isLoading: false);

  @override
  Future<UserAsset?> create({
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
    String? currency,
  }) async {
    if (!succeed) return null;
    final asset = UserAsset(
      id: 'new-1',
      assetType: assetType,
      label: label,
      value: value,
      purchaseDate: purchaseDate,
      createdAt: 0,
      updatedAt: 0,
      currency: currency ?? 'USD',
      reportingCurrency: currency ?? 'USD',
      reportingValue: value,
    );
    lastCreated = asset;
    return asset;
  }

  @override
  Future<bool> update(
    String id, {
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
  }) async {
    lastUpdate = (
      id: id,
      assetType: assetType,
      label: label,
      value: value,
      purchaseDate: purchaseDate,
    );
    return succeed;
  }
}

/// A no-op stand-in for the real refresh sweep, which reaches into a dozen
/// other providers the editor sheet's own tests have no business overriding.
class _NoopDataRefreshNotifier extends DataRefreshNotifier {
  @override
  Future<void> refreshForAssetChanged() async {}
}

Future<bool?> _openSheet(
  WidgetTester tester, {
  required AssetType type,
  UserAsset? asset,
  bool succeed = true,
  _FakeUserAssetsNotifier? notifier,
}) async {
  bool? result;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userAssetsProvider.overrideWith(
          () => notifier ?? _FakeUserAssetsNotifier(succeed: succeed),
        ),
        dataRefreshProvider.overrideWith(() => _NoopDataRefreshNotifier()),
        // Falls back to the type's own baked-in icon/colour/label — these
        // tests aren't about the DB-backed catalog, which has its own tests.
        assetTypesProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showAssetEditorSheet(
                  context,
                  type: type,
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
  return result;
}

void main() {
  testWidgets(
    'create: title reflects the chosen type, submit disabled until a valid value is entered',
    (tester) async {
      await _openSheet(tester, type: AssetType.gold);

      expect(find.text('Add Gold'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Add Asset'),
      );
      expect(button.onPressed, isNull); // no value yet

      await tester.enterText(find.widgetWithText(TextFormField, '0.00'), '250');
      await tester.pump();

      final buttonAfter = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Add Asset'),
      );
      expect(buttonAfter.onPressed, isNotNull);
    },
  );

  testWidgets('create: submitting a valid value saves and pops true', (
    tester,
  ) async {
    final notifier = _FakeUserAssetsNotifier();
    final result = await _openSheet(
      tester,
      type: AssetType.vehicle,
      notifier: notifier,
    );

    await tester.enterText(find.widgetWithText(TextFormField, '0.00'), '20000');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Asset'));
    await tester.pumpAndSettle();

    expect(notifier.lastCreated, isNotNull);
    expect(notifier.lastCreated!.value, 20000);
    expect(notifier.lastCreated!.assetType, AssetType.vehicle);
    expect(find.text('Add Gold'), findsNothing); // sheet is gone
  });

  testWidgets('create failure shows a toast and keeps the sheet open', (
    tester,
  ) async {
    await _openSheet(tester, type: AssetType.gold, succeed: false);

    await tester.enterText(find.widgetWithText(TextFormField, '0.00'), '250');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Asset'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't add the asset."), findsOneWidget);
    expect(find.text('Add Gold'), findsOneWidget); // sheet stayed open

    // Flush the toast's auto-dismiss timer so it doesn't outlive the test.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('edit: prefills label and value from the existing asset', (
    tester,
  ) async {
    final existing = UserAsset(
      id: 'a1',
      assetType: AssetType.gold,
      label: 'Wedding gold',
      value: 555.5,
      purchaseDate: DateTime(2026, 1, 15),
      createdAt: 0,
      updatedAt: 0,
      currency: 'USD',
      reportingCurrency: 'USD',
      reportingValue: 555.5,
    );
    await _openSheet(tester, type: AssetType.gold, asset: existing);

    expect(find.text('Edit Gold'), findsOneWidget);
    expect(find.text('Wedding gold'), findsOneWidget);
    expect(find.text('555.50'), findsOneWidget);
    // The currency field is only shown when creating, never when editing.
    expect(find.text('USD'), findsNothing);
  });

  testWidgets('edit: saving calls update with the edited value, not create', (
    tester,
  ) async {
    final existing = UserAsset(
      id: 'a1',
      assetType: AssetType.gold,
      label: 'Wedding gold',
      value: 555.5,
      createdAt: 0,
      updatedAt: 0,
      currency: 'USD',
      reportingCurrency: 'USD',
      reportingValue: 555.5,
    );
    final notifier = _FakeUserAssetsNotifier();
    await _openSheet(
      tester,
      type: AssetType.gold,
      asset: existing,
      notifier: notifier,
    );

    await tester.enterText(find.text('555.50'), '600');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save Changes'));
    await tester.pumpAndSettle();

    expect(notifier.lastCreated, isNull);
    expect(notifier.lastUpdate, isNotNull);
    expect(notifier.lastUpdate!.id, 'a1');
    expect(notifier.lastUpdate!.value, 600);
  });
}
