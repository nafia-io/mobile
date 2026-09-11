import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/home/subscription_blocked_banner.dart';

Widget _host({required bool readOnly}) => ProviderScope(
      overrides: [isReadOnlyProvider.overrideWithValue(readOnly)],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: const Scaffold(body: SubscriptionBlockedBanner()),
      ),
    );

void main() {
  testWidgets('shows when read-only', (tester) async {
    await tester.pumpWidget(_host(readOnly: true));
    await tester.pumpAndSettle();
    expect(find.text('Your subscription has ended'), findsOneWidget);
    expect(find.textContaining('changes are paused'), findsOneWidget);
  });

  testWidgets('is absent when entitled', (tester) async {
    await tester.pumpWidget(_host(readOnly: false));
    await tester.pumpAndSettle();
    expect(find.text('Your subscription has ended'), findsNothing);
  });

  testWidgets('has no dismiss affordance', (tester) async {
    await tester.pumpWidget(_host(readOnly: true));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });
}
