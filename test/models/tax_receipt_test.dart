import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/charity_organization.dart';
import 'package:nafia/models/tax_receipt.dart';

void main() {
  group('TaxReceiptInfo', () {
    test('says country, authority and kind of receipt', () {
      final ca = TaxReceiptInfo.fromJson({'available': true, 'country': 'CA', 'authority': 'CRA', 'registrationNumber': '000000042 RR 0001'});
      expect(ca.isCanada, isTrue);
      expect(ca.countryName, 'Canada');
      expect(ca.receiptKind, 'Official CRA donation receipt');

      final us = TaxReceiptInfo.fromJson({'available': true, 'country': 'us', 'authority': 'IRS'});
      expect(us.country, 'US');
      expect(us.countryName, 'United States');
      expect(us.receiptKind, 'IRS donation receipt');
    });

    test('an unavailable charity still carries its country', () {
      final off = TaxReceiptInfo.fromJson({'available': false, 'country': 'CA', 'authority': 'CRA'});
      expect(off.available, isFalse);
      expect(off.countryName, 'Canada');
      expect(off.registrationNumber, isNull);
    });

    test('a charity from a server that predates tax receipts has none to claim', () {
      final org = CharityOrganization.fromJson({
        'id': 1, 'name': 'Masjid', 'type': 'MASJID', 'addressLine1': '1 St', 'city': 'X', 'postalCode': '1',
        'country': 'US', 'latitude': 0, 'longitude': 0,
      });
      expect(org.taxReceipts, isNull);
    });

    test('a charity parses its tax receipt info', () {
      final org = CharityOrganization.fromJson({
        'id': 1, 'name': 'Masjid', 'type': 'MASJID', 'addressLine1': '1 St', 'city': 'X', 'postalCode': '1',
        'country': 'CA', 'latitude': 0, 'longitude': 0,
        'taxReceipts': {'available': true, 'country': 'CA', 'authority': 'CRA'},
      });
      expect(org.taxReceipts!.available, isTrue);
      expect(org.taxReceipts!.authority, 'CRA');
    });
  });

  group('TaxReceipt', () {
    test('the gift date is a calendar date, whatever the zone', () {
      final r = TaxReceipt.fromJson({
        'id': 'r1', 'serial': 'N0042-2026-000001', 'charityOrganizationId': 42, 'charityName': 'Masjid Al-Noor',
        'country': 'CA', 'authority': 'CRA', 'source': 'ROUND_UP', 'status': 'ISSUED', 'giftDate': '2026-10-09',
        'issuedAt': 1791729000000, 'currency': 'CAD', 'amountMinor': 2500, 'ready': true,
      });
      expect(r.giftDate, DateTime(2026, 10, 9));
      expect(r.source, TaxReceiptSource.roundUp);
      expect(r.cancelled, isFalse);
      expect(r.amountMinor, 2500);
    });

    test('page parsing keeps totals per country and currency', () {
      final page = TaxReceiptsPage.fromJson({
        'year': 2026, 'years': [2026, 2025],
        'totals': [
          {'country': 'CA', 'currency': 'CAD', 'amountMinor': 3500, 'count': 2},
          {'country': 'US', 'currency': 'USD', 'amountMinor': 4000, 'count': 1},
        ],
        'receipts': [],
        'donorProfileComplete': false,
        'pendingCount': 3,
      });
      expect(page.totals.map((t) => t.country), ['CA', 'US']);
      expect(page.donorProfileComplete, isFalse);
      expect(page.pendingCount, 3);
    });
  });

  group('donor details', () {
    test('canadian postal codes: letters that never appear are refused', () {
      expect(validatePostalCode('CA', 'M5V 3L9'), isNull);
      expect(validatePostalCode('CA', 'm5v3l9'), isNull);
      expect(validatePostalCode('CA', 'D5V 3L9'), isNotNull);
      expect(validatePostalCode('CA', 'M5V 3U9'), isNotNull);
      expect(validatePostalCode('CA', '02139'), isNotNull);
    });

    test('us zip codes', () {
      expect(validatePostalCode('US', '02139'), isNull);
      expect(validatePostalCode('US', '02139-1234'), isNull);
      expect(validatePostalCode('US', '2139'), isNotNull);
      expect(validatePostalCode('US', 'M5V 3L9'), isNotNull);
    });

    test('names allow real names and refuse digits and symbols', () {
      expect(isPlausibleName('Aisha'), isTrue);
      expect(isPlausibleName("O'Brien-Zoë"), isTrue);
      expect(isPlausibleName('Al Fahd'), isTrue);
      expect(isPlausibleName(''), isFalse);
      expect(isPlausibleName('R4hman'), isFalse);
      expect(isPlausibleName('<b>'), isFalse);
    });

    test('a profile prints as a receipt would', () {
      final p = DonorProfile.fromJson({
        'firstName': 'Aisha', 'middleInitial': 'k', 'lastName': 'Rahman', 'addressLine1': '20 Bay Street',
        'addressLine2': 'Unit 1204', 'city': 'Toronto', 'region': 'ON', 'postalCode': 'M5J 2N8', 'country': 'CA',
      });
      expect(p.fullName, 'Aisha K. Rahman');
      expect(p.streetLine, '20 Bay Street, Unit 1204');
      expect(p.cityLine, 'Toronto, ON M5J 2N8');
    });

    test('the response suggests the account name until a profile exists', () {
      final r = DonorProfileResponse.fromJson({'complete': false, 'suggestedFirstName': 'Aisha', 'suggestedLastName': 'Rahman'});
      expect(r.complete, isFalse);
      expect(r.profile, isNull);
      expect(r.suggestedFirstName, 'Aisha');
    });

    test('regions cover every province and the states', () {
      expect(regionsFor('CA').length, 13);
      expect(regionsFor('US').containsKey('NY'), isTrue);
      expect(regionsFor('ca').containsKey('ON'), isTrue);
    });
  });
}
