import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The three summary cards on the Round Ups screen (Accumulated / Next charge,
/// Selected accounts, Allocation) had drifted to three different label+value
/// scales — 10.5/15, 12/18 and 12/14. They now share `_CardLabel` and `_CardValue`,
/// which exist so a fourth card can't quietly invent a fourth scale.
void main() {
  final source = File(
    'lib/widgets/roundups/roundups_widgets.dart',
  ).readAsStringSync();

  String bodyOf(String className) {
    final start = source.indexOf('class $className extends StatelessWidget {');
    expect(start, isNot(-1), reason: '$className not found');
    final next = source.indexOf('\nclass ', start + 1);
    return source.substring(start, next == -1 ? source.length : next);
  }

  test('every summary card uses the shared label and value treatment', () {
    for (final card in const [
      '_AccrualSummaryCard',
      '_MetricCard',
      '_AllocationsCard',
    ]) {
      final body = bodyOf(card);
      expect(
        body.contains('_CardLabel'),
        isTrue,
        reason: '$card must use _CardLabel',
      );
      expect(
        body.contains('_CardValue'),
        isTrue,
        reason: '$card must use _CardValue',
      );
    }
  });

  test('no summary card hardcodes the old label or value sizes', () {
    for (final card in const ['_AccrualSummaryCard', '_MetricCard']) {
      final body = bodyOf(card);
      expect(
        body.contains('fontSize: 18'),
        isFalse,
        reason: '$card still uses the old 18px value',
      );
      expect(
        body.contains('fontSize: 12,\n'),
        isFalse,
        reason: '$card still uses the old 12px label',
      );
    }
  });

  test('the accumulated approximation sits beside the figure, not below it', () {
    // On its own line it made the card taller than the ones it sits with, for a
    // secondary number.
    final body = bodyOf('_AccrualSummaryCard');
    final valueAt = body.indexOf('_CardValue(overview.accumulatedLabel)');
    final approxAt = body.indexOf('reporting,');
    expect(valueAt, isNot(-1));
    expect(approxAt, greaterThan(valueAt));
    // Both inside the same Row, which is what puts them on one line.
    final between = body.substring(valueAt, approxAt);
    expect(
      between.contains('Column('),
      isFalse,
      reason: 'the approximation must not open a new Column below the figure',
    );
  });
}
