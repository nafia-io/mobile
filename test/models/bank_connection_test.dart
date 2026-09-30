import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/account_class.dart';
import 'package:nafia/models/bank_connection.dart';

void main() {
  group('AccountClass.fromWire', () {
    test('maps every known wire value', () {
      expect(AccountClass.fromWire('CASH'), AccountClass.cash);
      expect(AccountClass.fromWire('CREDIT'), AccountClass.credit);
      expect(AccountClass.fromWire('INVESTMENT'), AccountClass.investment);
      expect(AccountClass.fromWire('LOAN'), AccountClass.loan);
    });

    test(
      'an unrecognised or null value falls back to other, never a crash',
      () {
        expect(AccountClass.fromWire('SOMETHING_NEW'), AccountClass.other);
        expect(AccountClass.fromWire(null), AccountClass.other);
      },
    );

    test('isLiability is true only for credit and loan', () {
      expect(AccountClass.credit.isLiability, isTrue);
      expect(AccountClass.loan.isLiability, isTrue);
      expect(AccountClass.cash.isLiability, isFalse);
      expect(AccountClass.investment.isLiability, isFalse);
      expect(AccountClass.other.isLiability, isFalse);
    });
  });

  group('ConnectionAccount.fromJson', () {
    test('parses a cash account with no credit details', () {
      final acct = ConnectionAccount.fromJson({
        'externalId': 'acc-1',
        'name': 'Checking',
        'mask': '1234',
        'accountClass': 'CASH',
        'isLiability': false,
        'currentBalance': 1000.0,
        'availableBalance': 950.0,
        'currencyCode': 'USD',
        'balanceUpdatedAt': '2026-09-14T00:00:00Z',
        'creditDetails': null,
      });

      expect(acct.externalId, 'acc-1');
      expect(acct.accountClass, AccountClass.cash);
      expect(acct.currentBalance, 1000.0);
      expect(acct.creditDetails, isNull);
      expect(acct.balanceUpdatedAt, DateTime.parse('2026-09-14T00:00:00Z'));
    });

    test('parses a credit account with statement details', () {
      final acct = ConnectionAccount.fromJson({
        'externalId': 'acc-card',
        'name': 'Card',
        'accountClass': 'CREDIT',
        'isLiability': true,
        'currentBalance': 300.0,
        'creditLimit': 5000.0,
        'currencyCode': 'USD',
        'creditDetails': {
          'lastStatementBalance': 820.0,
          'lastStatementIssueDate': '2026-08-20',
          'nextPaymentDueDate': '2026-09-12',
          'minimumPaymentAmount': 35.0,
          'lastPaymentAmount': 100.0,
          'lastPaymentDate': '2026-08-15',
          'isOverdue': false,
        },
      });

      expect(acct.accountClass, AccountClass.credit);
      expect(acct.isLiability, isTrue);
      expect(acct.creditLimit, 5000.0);
      expect(acct.creditDetails?.lastStatementBalance, 820.0);
      expect(acct.creditDetails?.minimumPaymentAmount, 35.0);
      expect(
        acct.creditDetails?.nextPaymentDueDate,
        DateTime.parse('2026-09-12'),
      );
      expect(acct.creditDetails?.isOverdue, isFalse);
    });
  });

  group('BankConnection.fromJson', () {
    test('parses an active connection with its accounts', () {
      final conn = BankConnection.fromJson({
        'externalId': 'item-1',
        'institutionId': 'ins-1',
        'institutionName': 'Chase',
        'status': 'ACTIVE',
        'linkedAt': '2026-08-01T00:00:00Z',
        'lastSyncedAt': '2026-09-14T00:00:00Z',
        'disconnectedAt': null,
        'accounts': [
          {
            'externalId': 'acc-1',
            'name': 'Checking',
            'accountClass': 'CASH',
            'isLiability': false,
          },
        ],
      });

      expect(conn.displayName, 'Chase');
      expect(conn.status, ConnectionStatus.active);
      expect(conn.disconnectedAt, isNull);
      expect(conn.accounts, hasLength(1));
    });

    test(
      'a missing institution name falls back to a generic placeholder, never the raw id',
      () {
        final conn = BankConnection.fromJson({
          'externalId': 'item-2',
          'institutionId': 'ins_abc123',
          'institutionName': null,
          'status': 'ACTIVE',
          'linkedAt': '2026-08-01T00:00:00Z',
          'accounts': [],
        });

        expect(conn.displayName, 'Bank');
        expect(conn.displayName, isNot(contains('ins_')));
      },
    );

    test(
      'parses institution url, accent color and logo when the server has resolved them',
      () {
        final conn = BankConnection.fromJson({
          'externalId': 'item-5',
          'institutionId': 'ins-5',
          'institutionName': 'Chase',
          'status': 'ACTIVE',
          'linkedAt': '2026-08-01T00:00:00Z',
          'accounts': [],
          'institutionUrl': 'https://chase.com',
          'institutionPrimaryColor': '#117ACA',
          'institutionLogo': 'aGVsbG8=',
        });

        expect(conn.institutionUrl, 'https://chase.com');
        expect(conn.institutionPrimaryColor, '#117ACA');
        expect(conn.institutionLogo, 'aGVsbG8=');
      },
    );

    test('missing institution extras default to null rather than throwing', () {
      final conn = BankConnection.fromJson({
        'externalId': 'item-6',
        'status': 'ACTIVE',
        'linkedAt': '2026-08-01T00:00:00Z',
        'accounts': [],
      });

      expect(conn.institutionUrl, isNull);
      expect(conn.institutionPrimaryColor, isNull);
      expect(conn.institutionLogo, isNull);
    });

    test('parses SYNCING and DISCONNECTED statuses', () {
      final syncing = BankConnection.fromJson({
        'externalId': 'item-3',
        'status': 'SYNCING',
        'linkedAt': '2026-08-01T00:00:00Z',
        'accounts': [],
      });
      final disconnected = BankConnection.fromJson({
        'externalId': 'item-4',
        'status': 'DISCONNECTED',
        'linkedAt': '2026-08-01T00:00:00Z',
        'disconnectedAt': '2026-09-01T00:00:00Z',
        'accounts': [],
      });

      expect(syncing.status, ConnectionStatus.syncing);
      expect(disconnected.status, ConnectionStatus.disconnected);
      expect(
        disconnected.disconnectedAt,
        DateTime.parse('2026-09-01T00:00:00Z'),
      );
    });
  });

  group('ConnectionsSummary.fromJson', () {
    test('parses the whole response', () {
      final summary = ConnectionsSummary.fromJson({
        'currency': 'USD',
        'netWorth': 700.0,
        'assets': 1000.0,
        'liabilities': 300.0,
        'incomplete': false,
        'connections': [
          {
            'externalId': 'item-1',
            'status': 'ACTIVE',
            'linkedAt': '2026-08-01T00:00:00Z',
            'accounts': [],
          },
        ],
      });

      expect(summary.netWorth, 700.0);
      expect(summary.assets, 1000.0);
      expect(summary.liabilities, 300.0);
      expect(summary.connections, hasLength(1));
    });

    test('empty() is a safe zero-value default', () {
      final empty = ConnectionsSummary.empty();
      expect(empty.netWorth, 0);
      expect(empty.connections, isEmpty);
    });
  });
}
