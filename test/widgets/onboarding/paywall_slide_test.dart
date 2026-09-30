import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/widgets/onboarding/slides/paywall_slide.dart';

Offering _offering({
  int trialDays = 7,
  int priceCents = 499,
  bool trialEnabled = true,
}) => Offering(
  planId: 'nafia_monthly',
  priceCents: priceCents,
  currency: 'USD',
  periodDays: 30,
  trialEnabled: trialEnabled,
  trialDays: trialDays,
  provider: 'mock',
  mock: true,
);

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets(
    'renders the server-configured trial length and price, not hardcoded values',
    (tester) async {
      await tester.pumpWidget(
        _host(
          PaywallSlide(
            offering: _offering(trialDays: 14, priceCents: 999),
            trialAvailable: true,
            purchasing: false,
            onSubscribe: () {},
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));

      expect(find.textContaining('14 days free'), findsOneWidget);
      expect(find.textContaining(r'$9.99'), findsWidgets);
      expect(find.text('Start 14-day free trial'), findsOneWidget);
    },
  );

  testWidgets('a different config produces different copy', (tester) async {
    await tester.pumpWidget(
      _host(
        PaywallSlide(
          offering: _offering(trialDays: 3, priceCents: 299),
          trialAvailable: true,
          purchasing: false,
          onSubscribe: () {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.textContaining('3 days free'), findsOneWidget);
    expect(find.textContaining(r'$2.99'), findsWidgets);
  });

  testWidgets(
    'no trial available -> the CTA is Subscribe, no free-trial pill',
    (tester) async {
      await tester.pumpWidget(
        _host(
          PaywallSlide(
            offering: _offering(),
            trialAvailable: false,
            purchasing: false,
            onSubscribe: () {},
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('Subscribe'), findsOneWidget);
      expect(find.textContaining('days free'), findsNothing);
    },
  );

  testWidgets('the CTA is disabled while purchasing', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        PaywallSlide(
          offering: _offering(),
          trialAvailable: true,
          purchasing: true,
          onSubscribe: () => taps++,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
    expect(taps, 0);
  });

  testWidgets('the provision verse is shown, not a charity verse', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        PaywallSlide(
          offering: _offering(),
          trialAvailable: true,
          purchasing: false,
          onSubscribe: () {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.textContaining('HUD 11:6'), findsOneWidget);
    expect(find.textContaining('provision is upon Allah'), findsOneWidget);
  });
}
