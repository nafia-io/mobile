import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/net_worth_breakdown.dart';

void main() {
  group('NetWorthBreakdownItem.fromJson', () {
    test('parses a full item', () {
      final item = NetWorthBreakdownItem.fromJson({
        'id': 'acc-1',
        'kind': 'account',
        'name': 'Checking',
        'subtitle': 'Chase · 1234',
        'amount': 1000.0,
        'currency': 'USD',
        'isLiability': false,
      });

      expect(item.id, 'acc-1');
      expect(item.kind, 'account');
      expect(item.name, 'Checking');
      expect(item.subtitle, 'Chase · 1234');
      expect(item.amount, 1000.0);
      expect(item.currency, 'USD');
      expect(item.isLiability, isFalse);
    });

    test(
      'defaults kind to account, currency to USD, isLiability to false, subtitle to null',
      () {
        final item = NetWorthBreakdownItem.fromJson({
          'id': 'asset-1',
          'name': 'Gold',
          'amount': 500.0,
        });

        expect(item.kind, 'account');
        expect(item.subtitle, isNull);
        expect(item.currency, 'USD');
        expect(item.isLiability, isFalse);
      },
    );
  });

  group('NetWorthBreakdownGroup.fromJson', () {
    test('parses a group with nested items', () {
      final group = NetWorthBreakdownGroup.fromJson({
        'key': 'MANUAL_ASSET',
        'label': 'Assets',
        'subtotal': 1500.0,
        'incomplete': false,
        'items': [
          {
            'id': 'asset-1',
            'kind': 'asset',
            'name': 'Gold',
            'amount': 500.0,
            'currency': 'USD',
            'isLiability': false,
          },
          {
            'id': 'asset-2',
            'kind': 'asset',
            'name': 'Car',
            'amount': 1000.0,
            'currency': 'USD',
            'isLiability': false,
          },
        ],
      });

      expect(group.key, 'MANUAL_ASSET');
      expect(group.label, 'Assets');
      expect(group.subtotal, 1500.0);
      expect(group.incomplete, isFalse);
      expect(group.items, hasLength(2));
      expect(group.items.first.name, 'Gold');
    });

    test(
      'defaults subtotal to 0, incomplete to false, items to empty when absent',
      () {
        final group = NetWorthBreakdownGroup.fromJson({
          'key': 'CASH',
          'label': 'Cash',
        });

        expect(group.subtotal, 0.0);
        expect(group.incomplete, isFalse);
        expect(group.items, isEmpty);
      },
    );
  });

  group('NetWorthBreakdown.fromJson', () {
    test('parses a full breakdown with groups', () {
      final breakdown = NetWorthBreakdown.fromJson({
        'currency': 'USD',
        'netWorth': 2000.0,
        'assets': 2500.0,
        'liabilities': 500.0,
        'incomplete': false,
        'groups': [
          {
            'key': 'CASH',
            'label': 'Cash',
            'subtotal': 1000.0,
            'incomplete': false,
            'items': [],
          },
          {
            'key': 'MANUAL_ASSET',
            'label': 'Assets',
            'subtotal': 1500.0,
            'incomplete': false,
            'items': [],
          },
        ],
      });

      expect(breakdown.currency, 'USD');
      expect(breakdown.netWorth, 2000.0);
      expect(breakdown.assets, 2500.0);
      expect(breakdown.liabilities, 500.0);
      expect(breakdown.incomplete, isFalse);
      expect(breakdown.groups, hasLength(2));
    });

    test(
      'defaults every numeric/bool field and groups to empty when the map is empty',
      () {
        final breakdown = NetWorthBreakdown.fromJson(const {});

        expect(breakdown.currency, 'USD');
        expect(breakdown.netWorth, 0.0);
        expect(breakdown.assets, 0.0);
        expect(breakdown.liabilities, 0.0);
        expect(breakdown.incomplete, isFalse);
        expect(breakdown.groups, isEmpty);
      },
    );

    test('reads the signed Amanah net and its group, which is not an asset or a liability', () {
      final breakdown = NetWorthBreakdown.fromJson({
        'currency': 'USD',
        'netWorth': 700.0,
        'assets': 1000.0,
        'liabilities': 0.0,
        'amanah': -300.0,
        'incomplete': false,
        'groups': [
          {
            'key': 'CASH',
            'label': 'Cash',
            'subtotal': 1000.0,
            'incomplete': false,
            'items': [],
          },
          {
            'key': 'AMANAH',
            'label': 'Amanah',
            'subtotal': -300.0,
            'incomplete': false,
            'items': [
              {
                'id': 'am-1',
                'kind': 'amanah',
                'name': 'Car repair',
                'subtitle': 'You owe Ali',
                'amount': -500.0,
                'currency': 'USD',
                'isLiability': true,
              },
            ],
          },
        ],
      });

      expect(breakdown.amanah, -300.0);
      // The group sits beside the account groups but never leaks into either half of
      // assets: the four parts must add back to net worth.
      expect(breakdown.bankSubtotal, 1000.0);
      expect(breakdown.manualAssetSubtotal, 0.0);
      expect(
        breakdown.bankSubtotal +
            breakdown.manualAssetSubtotal -
            breakdown.liabilities +
            breakdown.amanah,
        breakdown.netWorth,
      );
      final item = breakdown.groups.last.items.single;
      expect(item.kind, 'amanah');
      expect(item.amount, -500.0);
      expect(item.isLiability, isTrue);
    });

    test('amanah defaults to zero for a server that predates it', () {
      expect(NetWorthBreakdown.fromJson(const {}).amanah, 0.0);
      expect(NetWorthBreakdown.empty().amanah, 0.0);
    });

    test('empty() matches the all-zero/no-groups default', () {
      final empty = NetWorthBreakdown.empty();

      expect(empty.currency, 'USD');
      expect(empty.netWorth, 0);
      expect(empty.assets, 0);
      expect(empty.liabilities, 0);
      expect(empty.incomplete, isFalse);
      expect(empty.groups, isEmpty);
    });
  });
}
