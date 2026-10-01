import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The last onboarding step used to hold the user on a spinner until the first sync finished —
/// minutes, for a real bank's history, with nothing to do and no sign of how long was left. It now
/// hands over to Home the moment a bank is linked, where `SyncStatusBanner` shows progress and the
/// app refreshes itself as data lands.
///
/// Source-read rather than driven: reaching the "linked" branch needs Plaid's native SDK.
void main() {
  late String source;
  setUpAll(() {
    source = File(
      'lib/widgets/onboarding/slides/account_setup_slide.dart',
    ).readAsStringSync();
  });

  test('advances as soon as a bank is linked', () {
    final linked = source.indexOf('case PlaidLinkOutcome.linked:');
    final next = source.indexOf('case PlaidLinkOutcome.cancelled:');
    expect(linked, isNonNegative);
    expect(source.substring(linked, next).contains('widget.onDone()'), isTrue);
  });

  test('does not wait on, or watch, the sync', () {
    expect(source.contains('syncPollerProvider'), isFalse);
    expect(source.contains('syncStatusProvider'), isFalse);
    expect(source.contains('Syncing your transactions'), isFalse);
  });
}
