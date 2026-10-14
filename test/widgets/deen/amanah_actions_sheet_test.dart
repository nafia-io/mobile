import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import '../../support/library_source.dart';

/// The debt/loan "..." menu was a stack of bare `ListTile`s with default
/// padding; it is now built from the same shared `ActionSheetMenuRow` as
/// every other "..."/"+" menu in the app (`showGoalOptionsSheet`,
/// `showRoundUpsOptionsSheet`, etc — see `widgets/action_sheet_menu.dart`).
/// A settled record can also be reopened ("Unmark as Complete") — the
/// inverse of "Mark as Complete".
void main() {
  final sheet = readLibrarySource('lib/widgets/deen/deen_widgets.dart');
  final actionSheetMenu = File(
    'lib/widgets/action_sheet_menu.dart',
  ).readAsStringSync();
  final provider = File(
    'lib/providers/amanah_provider.dart',
  ).readAsStringSync();
  final api = File('lib/services/api/amanah_api.dart').readAsStringSync();

  group('actions sheet UI standard', () {
    test('rows use the shared ActionSheetMenuRow, not bare ListTile', () {
      final actions = sheet.substring(sheet.indexOf('void _showAmanahActions'));
      final body = actions.substring(
        0,
        actions.indexOf('\nColor _cardAccentColor'),
      );
      expect(body.contains('ActionSheetMenuRow('), isTrue);
      expect(
        body.contains('ListTile('),
        isFalse,
        reason: 'the actions sheet should no longer use raw ListTiles',
      );
    });

    test('ActionSheetMenuRow uses a 44dp plate and 14px row padding', () {
      final row = actionSheetMenu.substring(
        actionSheetMenu.indexOf('class ActionSheetMenuRow'),
      );
      expect(row.contains('width: 44'), isTrue);
      expect(row.contains('symmetric(vertical: 14)'), isTrue);
    });

    test('sheet renders with a rounded top and a surface background', () {
      final actions = sheet.substring(sheet.indexOf('void _showAmanahActions'));
      final call = actions.substring(0, actions.indexOf('builder:'));
      expect(call.contains('backgroundColor: context.nc.surface'), isTrue);
      expect(call.contains('RoundedRectangleBorder'), isTrue);
    });
  });

  group('unmark as complete', () {
    test(
      'settled records show an "Unmark as Complete" row wired to markUnpaid',
      () {
        expect(sheet.contains("title: 'Unmark as Complete'"), isTrue);
        expect(sheet.contains('n.markUnpaid(record.id)'), isTrue);
      },
    );

    test(
      'provider exposes markUnpaid with an optimistic isPaid:false patch',
      () {
        expect(
          provider.contains('Future<void> markUnpaid(String id) async'),
          isTrue,
        );
        expect(provider.contains('r.copyWith(isPaid: false)'), isTrue);
        expect(provider.contains('AmanahApi.markAmanahUnpaid(id)'), isTrue);
      },
    );

    test('AmanahApi.markAmanahUnpaid posts to the mark-unpaid endpoint', () {
      expect(
        api.contains('static Future<AmanahRecord> markAmanahUnpaid(String id)'),
        isTrue,
      );
      expect(api.contains(r"/api/amanah/$id/mark-unpaid"), isTrue);
    });
  });
}
