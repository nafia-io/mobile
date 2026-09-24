import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/user_asset.dart';

void main() {
  group('AssetType.fromWire', () {
    test('round-trips every known wire value', () {
      for (final type in AssetType.values) {
        expect(AssetType.fromWire(type.wire), type);
      }
    });

    test('falls back to other for an unrecognized or null wire value', () {
      expect(AssetType.fromWire('SOMETHING_NEW'), AssetType.other);
      expect(AssetType.fromWire(null), AssetType.other);
    });
  });

  group('UserAsset.fromJson', () {
    test('parses a full row', () {
      final asset = UserAsset.fromJson({
        'id': 'a1',
        'assetType': 'GOLD',
        'label': 'Wedding gold',
        'value': 500.5,
        'purchaseDate': '2026-01-15',
        'disposedOn': null,
        'createdAt': 1000,
        'updatedAt': 2000,
        'currency': 'AED',
        'reportingCurrency': 'USD',
        'reportingValue': 136.25,
      });

      expect(asset.id, 'a1');
      expect(asset.assetType, AssetType.gold);
      expect(asset.label, 'Wedding gold');
      expect(asset.value, 500.5);
      expect(asset.purchaseDate, DateTime.parse('2026-01-15'));
      expect(asset.disposedOn, isNull);
      expect(asset.currency, 'AED');
      expect(asset.reportingCurrency, 'USD');
      expect(asset.reportingValue, 136.25);
      expect(asset.isDisposed, isFalse);
      expect(asset.incomplete, isFalse);
      expect(asset.displayName, 'Wedding gold');
    });

    test(
      'defaults currency/reportingCurrency to USD and reportingValue to value when absent',
      () {
        final asset = UserAsset.fromJson({
          'id': 'a2',
          'assetType': 'VEHICLE',
          'label': null,
          'value': 20000,
          'purchaseDate': null,
          'disposedOn': '2026-09-10',
          'createdAt': 1000,
          'updatedAt': 2000,
        });

        expect(asset.currency, 'USD');
        expect(asset.reportingCurrency, 'USD');
        expect(asset.reportingValue, 20000);
        expect(asset.isDisposed, isTrue);
        expect(asset.displayName, 'Vehicle'); // falls back to the type label
      },
    );

    test(
      'incomplete is true when reportingValue is explicitly null (FX conversion failed)',
      () {
        final asset = UserAsset.fromJson({
          'id': 'a3',
          'assetType': 'CRYPTO',
          'label': null,
          'value': 1.5,
          'purchaseDate': null,
          'disposedOn': null,
          'createdAt': 1000,
          'updatedAt': 2000,
          'currency': 'BTC',
          'reportingCurrency': 'USD',
          'reportingValue': null,
        });

        expect(asset.incomplete, isTrue);
      },
    );

    test(
      'an unrecognized assetType wire value falls back to other rather than throwing',
      () {
        final asset = UserAsset.fromJson({
          'id': 'a4',
          'assetType': 'SOMETHING_NEW',
          'label': null,
          'value': 10,
          'purchaseDate': null,
          'disposedOn': null,
          'createdAt': 1000,
          'updatedAt': 2000,
        });

        expect(asset.assetType, AssetType.other);
      },
    );
  });
}
