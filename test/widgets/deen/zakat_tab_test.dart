import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/zakat_overview.dart';
import 'package:nafia/providers/zakat_provider.dart';
import 'package:nafia/widgets/deen/deen_widgets.dart';

Widget _host({ZakatOverview? data, Brightness brightness = Brightness.light}) {
  return ProviderScope(
    overrides: [
      if (data != null) zakatOverviewProvider.overrideWithValue(data),
    ],
    child: MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        extensions: [
          brightness == Brightness.dark
              ? NafiaThemeExt.dark
              : NafiaThemeExt.light,
        ],
      ),
      home: const Scaffold(body: ZakatTabContent()),
    ),
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('shows the hawl, nisab and tools from the overview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    expect(find.text('YOUR ZAKAT COMPANION'), findsOneWidget);
    expect(find.text('Month 7 of 12'), findsOneWidget);
    expect(find.text('5 months remaining'), findsOneWidget);
    expect(find.text('Due 18 Jumada I 1448'), findsOneWidget);
    expect(find.text('Above nisab'), findsOneWidget);
    expect(find.text('Gold · 85g'), findsOneWidget);
    expect(find.text('Silver · 595g'), findsOneWidget);
    expect(find.text(r'$12,000.00'), findsOneWidget);
    expect(find.text(r'$1,650.00'), findsOneWidget);
    for (final t in [
      'Calculate zakat',
      'Pay zakat',
      'Zakat Academy',
      'History & logs',
      'Calculate for someone else',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('follows the data it is given', (tester) async {
    tester.view.physicalSize = const Size(402 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        data: const ZakatOverview(
          hawlMonth: 11,
          hawlMonths: 12,
          aboveNisab: false,
          dueHijri: '3 Rajab 1448',
          currency: 'USD',
          goldGrams: 85,
          silverGrams: 595,
          goldValue: 9000,
          silverValue: 900,
          updatedLabel: '8:00 AM',
          basis: NisabBasis.gold,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Month 11 of 12'), findsOneWidget);
    expect(find.text('1 month remaining'), findsOneWidget);
    expect(find.text('Below nisab'), findsOneWidget);
    expect(find.textContaining('uses the gold threshold'), findsOneWidget);
    expect(find.textContaining('updated 8:00 AM'), findsOneWidget);
  });

  testWidgets('the (i) button explains nisab', (tester) async {
    tester.view.physicalSize = const Size(402 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('zakat-nisab-info')));
    await tester.pumpAndSettle();

    expect(find.text('About nisab'), findsWidgets);
    expect(find.textContaining('minimum wealth'), findsOneWidget);
  });

  testWidgets('renders in dark mode without overflow', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(brightness: Brightness.dark));
    await tester.pumpAndSettle();

    expect(find.text('Month 7 of 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
