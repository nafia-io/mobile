import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/clock_provider.dart';
import 'package:nafia/providers/deen_tab_request_provider.dart';
import 'package:nafia/providers/sadaqah_provider.dart';
import 'package:nafia/screens/deen_screen.dart';
import 'package:nafia/widgets/navigation/page_tab_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSadaqah extends SadaqahNotifier {
  @override
  SadaqahState build() =>
      const SadaqahState(total: 0, isLoadingTotal: false, items: [], isLoadingItems: false);

  @override
  Future<void> fetch() async {}
}

/// No midnight `Timer`, which the test binding would flag as left pending.
class _FixedClock extends ClockDayNotifier {
  @override
  DateTime build() => DateTime(2026, 10, 14);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, {DeenSection? requested}) async {
    tester.view.physicalSize = const Size(402, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        sadaqahProvider.overrideWith(_FakeSadaqah.new),
        clockDayProvider.overrideWith(_FixedClock.new),
      ],
    );
    addTearDown(container.dispose);
    if (requested != null) {
      container.read(deenTabRequestProvider.notifier).request(requested);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NafiaTheme.light, home: const DeenScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  int selectedHeaderTab(WidgetTester tester) =>
      tester.widget<PageTabHeader>(find.byType(PageTabHeader)).selectedIndex;

  testWidgets('with no request Deen opens on Sadaqah, as it always did', (tester) async {
    await pump(tester);
    expect(selectedHeaderTab(tester), 1);
  });

  testWidgets('a request made before Deen is built opens it on Amana and is consumed', (tester) async {
    await pump(tester, requested: DeenSection.amanah);
    expect(selectedHeaderTab(tester), 0);
    expect(container.read(deenTabRequestProvider), isNull);
  });

  testWidgets('a request made while Deen is already up moves it to Amana', (tester) async {
    await pump(tester);
    expect(selectedHeaderTab(tester), 1);

    container.read(deenTabRequestProvider.notifier).request(DeenSection.amanah);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(selectedHeaderTab(tester), 0);
    expect(container.read(deenTabRequestProvider), isNull);
  });
}
