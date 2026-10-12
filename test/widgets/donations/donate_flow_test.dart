import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/charity_organization.dart';
import 'package:nafia/models/donation.dart';
import 'package:nafia/models/donation_quote.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/charity_organizations_provider.dart';
import 'package:nafia/screens/masjid_selection_screen.dart';
import 'package:nafia/services/location_service.dart';
import 'package:nafia/widgets/donations/donate/amount_step.dart';
import 'package:nafia/widgets/donations/donate/donate_parts.dart';
import 'package:nafia/widgets/donations/donate/fund_step.dart';
import 'package:nafia/widgets/donations/donate/masjid_step.dart';
import 'package:nafia/widgets/donations/donate/review_step.dart';
import 'package:nafia/widgets/navigation/header_back_button.dart';

CharityOrganization _org(
  int id,
  String name, {
  String city = 'Toronto',
  String state = 'ON',
  double? km,
  List<CharityFund>? funds,
  String? description,
}) => CharityOrganization(
  id: id,
  name: name,
  description: description,
  type: CharityOrganizationType.masjid,
  addressLine1: '1 Main St',
  city: city,
  state: state,
  postalCode: 'M1M 1M1',
  country: 'CA',
  latitude: 43.7,
  longitude: -79.3,
  distanceKm: km,
  funds:
      funds ??
      const [
        CharityFund(
          id: 1,
          label: 'General Fund',
          description: 'Running costs',
          iconKey: 'general',
          currency: 'cad',
          chargesEnabled: true,
        ),
      ],
);

class _FakeApi extends CharitySearchApi {
  LocationPermissionResult status;
  int prompts = 0;
  int settingsOpened = 0;
  final searches = <({String? search, double? lat})>[];

  _FakeApi({this.status = LocationPermissionResult.deniedCanRetry});

  @override
  Future<LocationPermissionResult> checkStatus() async => status;

  @override
  Future<LocationPermissionResult> requestPermission() async {
    prompts++;
    status = LocationPermissionResult.granted;
    return status;
  }

  @override
  Future<({double lat, double lng})?> position() => positionFuture ?? Future.value((lat: 43.77, lng: -79.25));

  /// When set, [position] answers with it instead of at once (a phone with no fix yet).
  Future<({double lat, double lng})?>? positionFuture;

  @override
  Future<List<CharityOrganization>> search({
    String? search,
    double? lat,
    double? lng,
    int limit = 50,
    int offset = 0,
  }) async {
    searches.add((search: search, lat: lat));
    final located = lat != null;
    final all = [
      _org(1, 'Masjid An-Noor', km: located ? 0.8 : null),
      _org(2, 'Islamic Centre of Mississauga', city: 'Mississauga', km: located ? 31 : null),
    ];
    if (search == null || search.isEmpty) return all;
    return all.where((o) => o.name.toLowerCase().contains(search.toLowerCase())).toList();
  }

  @override
  Future<CharityOrganization> profile(int id) async => _org(id, 'Masjid An-Noor');

  @override
  Future<void> openSettingsFor(LocationPermissionResult status) async => settingsOpened++;
}

/// A directory of [total] masjids that answers by page, like the server.
class _PagedApi extends _FakeApi {
  final int total;
  int? failOffset;
  final calls = <({String? search, int offset, int limit})>[];
  _PagedApi(this.total);

  List<int> get offsets => [for (final c in calls) c.offset];

  @override
  Future<List<CharityOrganization>> search({
    String? search,
    double? lat,
    double? lng,
    int limit = 50,
    int offset = 0,
  }) async {
    calls.add((search: search, offset: offset, limit: limit));
    if (offset == failOffset) throw Exception('network');
    final all = [for (var i = 1; i <= total; i++) _org(i, 'Masjid ${i.toString().padLeft(3, '0')}')];
    final matching = search == null || search.isEmpty
        ? all
        : all.where((o) => o.name.toLowerCase().contains(search.toLowerCase())).toList();
    return matching.skip(offset).take(limit).toList();
  }
}

Widget _host(Widget child, _FakeApi api) => ProviderScope(
  overrides: [charitySearchApiProvider.overrideWithValue(api), primaryCurrencyProvider.overrideWithValue('CAD')],
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: child),
  ),
);

class _MasjidHarness extends ConsumerStatefulWidget {
  final ValueChanged<CharityOrganization> onPicked;
  const _MasjidHarness({required this.onPicked});
  @override
  ConsumerState<_MasjidHarness> createState() => _MasjidHarnessState();
}

class _MasjidHarnessState extends ConsumerState<_MasjidHarness> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(charityOrganizationsProvider.notifier)
          .initialize(firstPageSize: charityFirstPageSize(MediaQuery.sizeOf(context).height));
    });
  }

  @override
  Widget build(BuildContext context) => DonateMasjidStep(onPicked: widget.onPicked, miles: false);
}

void main() {
  group('CharityOrganization', () {
    test('initials skip the words every masjid shares', () {
      expect(_org(1, 'Masjid An-Noor').initials, 'AN');
      expect(_org(1, 'Toronto East Islamic Centre').initials, 'TE');
      expect(_org(1, 'Islamic Centre of Mississauga').initials, 'MI');
    });

    test('distance is in the region’s units and never mixed', () {
      final o = _org(1, 'X', km: 3.4);
      expect(o.distanceLabelIn(miles: false), '3.4 km');
      expect(o.distanceLabelIn(miles: true), '2.1 mi');
      expect(_org(1, 'X', km: 158).distanceLabelIn(miles: false), '158 km');
      expect(_org(1, 'X').distanceLabelIn(miles: false), isNull);
      expect(CharityOrganization.regionUsesMiles('US'), isTrue);
      expect(CharityOrganization.regionUsesMiles('CA'), isFalse);
    });
  });

  group('Which masjid?', () {
    testWidgets('opening never prompts for location; it explains and lists A–Z', (tester) async {
      final api = _FakeApi();
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      expect(api.prompts, 0);
      expect(find.byKey(const Key('donate-location-prompt')), findsOneWidget);
      expect(find.text('See what’s closest to you'), findsOneWidget);
      expect(find.text('ALL MASJIDS · A–Z'), findsOneWidget);
      expect(find.text('Masjid An-Noor'), findsOneWidget);
      expect(find.textContaining(' km'), findsNothing);
    });

    testWidgets('“Use my location” asks, then lists nearest first with distances', (tester) async {
      final api = _FakeApi();
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('donate-location-allow')));
      await tester.pumpAndSettle();

      expect(api.prompts, 1);
      expect(api.searches.last.lat, isNotNull);
      expect(find.byKey(const Key('donate-location-prompt')).hitTestable(), findsNothing);
      expect(find.text('NEAREST TO YOU'), findsOneWidget);
      expect(find.text('Using your location'), findsOneWidget);
      expect(find.text('0.8 km'), findsOneWidget);
    });

    testWidgets('already allowed: nearest first with no card and no prompt', (tester) async {
      final api = _FakeApi(status: LocationPermissionResult.granted);
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      expect(api.prompts, 0);
      expect(find.byKey(const Key('donate-location-prompt')).hitTestable(), findsNothing);
      expect(find.text('31 km'), findsOneWidget);
    });

    testWidgets('blocked for good: the action is Settings, and search still works', (tester) async {
      final api = _FakeApi(status: LocationPermissionResult.deniedForever);
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      expect(find.text('Location is off for Nafia'), findsOneWidget);
      await tester.tap(find.byKey(const Key('donate-location-allow')));
      await tester.pumpAndSettle();
      expect(api.settingsOpened, 1);
      expect(api.prompts, 0);

      await tester.enterText(find.byKey(const Key('donate-masjid-search')), 'noor');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(api.searches.last.search, 'noor');
      expect(find.text('1 RESULT · A–Z'), findsOneWidget);
      // Typing puts the card away; a quiet line under the results offers location again.
      expect(find.byKey(const Key('donate-location-prompt')).hitTestable(), findsNothing);
      expect(find.byKey(const Key('donate-location-hint')), findsOneWidget);
    });

    testWidgets('“Not now” puts the card away', (tester) async {
      final api = _FakeApi();
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('donate-location-prompt')).hitTestable(), findsNothing);
      expect(api.prompts, 0);
    });

    testWidgets('coming back from Settings with location on picks it up', (tester) async {
      final api = _FakeApi(status: LocationPermissionResult.deniedForever);
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      api.status = LocationPermissionResult.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('NEAREST TO YOU'), findsOneWidget);
      expect(api.prompts, 0);
    });

    testWidgets('a position that never arrives does not hold the list back', (tester) async {
      final api = _FakeApi(status: LocationPermissionResult.granted)
        ..positionFuture = Completer<({double lat, double lng})?>().future;
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      expect(find.text('Masjid An-Noor'), findsOneWidget);
      expect(find.text('ALL MASJIDS · A–Z'), findsOneWidget);

      // After the wait runs out it settles for the A–Z list and stays there.
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(find.text('Masjid An-Noor'), findsOneWidget);
      expect(find.text('ALL MASJIDS · A–Z'), findsOneWidget);
    });

    testWidgets('the list reorders by distance when the position does arrive', (tester) async {
      final position = Completer<({double lat, double lng})?>();
      final api = _FakeApi(status: LocationPermissionResult.granted)..positionFuture = position.future;
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();
      expect(find.text('ALL MASJIDS · A–Z'), findsOneWidget);

      position.complete((lat: 43.77, lng: -79.25));
      await tester.pumpAndSettle();
      expect(find.text('NEAREST TO YOU'), findsOneWidget);
      expect(find.text('0.8 km'), findsOneWidget);
    });

    testWidgets('a row says where the masjid is, not how many funds it has', (tester) async {
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), _FakeApi()));
      await tester.pumpAndSettle();
      expect(find.text('Toronto, ON'), findsWidgets);
      expect(find.descendant(of: find.byType(MasjidRow), matching: find.textContaining('fund')), findsNothing);
    });

    testWidgets('tapping a masjid is the answer', (tester) async {
      final api = _FakeApi();
      CharityOrganization? picked;
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (o) => picked = o), api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masjid An-Noor'));
      expect(picked?.id, 1);
    });
  });

  group('Lazy loading', () {
    // A jump, not a drag: a drag ends in a fling that carries on into the page it just loaded.
    Future<void> scrollToEnd(WidgetTester tester) async {
      final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }

    // The default test screen is 600 logical pixels tall.
    final first = charityFirstPageSize(600);
    String row(int n) => 'Masjid ${n.toString().padLeft(3, '0')}';

    test('the first page is the rows the screen shows plus a few to scroll into', () {
      expect(charityFirstPageSize(852), 10, reason: 'a current phone shows about 6 rows under the search');
      expect(charityFirstPageSize(667), 8, reason: 'never fewer than a short phone needs');
      expect(charityFirstPageSize(1180), 14, reason: 'a tablet shows more');
      expect(charityFirstPageSize(5000), 30, reason: 'and there is a ceiling');
    });

    testWidgets('only a screenful is asked for, and the rest come as the list is scrolled', (tester) async {
      final api = _PagedApi(45);
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      expect(api.calls.single.limit, first);
      expect(api.offsets, [0]);
      expect(find.text(row(1)), findsOneWidget);
      expect(find.text(row(first + 1), skipOffstage: false), findsNothing);

      // Later pages are small and fixed; keep scrolling until nothing more is asked for.
      var guard = 0;
      while (true) {
        final before = api.calls.length;
        await scrollToEnd(tester);
        if (api.calls.length == before) break;
        expect(api.calls.last.limit, kCharityPageSize);
        expect(++guard, lessThan(10));
      }
      expect(api.offsets, [0, for (var o = first; o < 45; o += kCharityPageSize) o]);
      expect(find.text(row(45)), findsOneWidget, reason: 'every masjid ends up reachable');
    });

    testWidgets('a new search starts again from the first page', (tester) async {
      final api = _PagedApi(45);
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();
      await scrollToEnd(tester);
      expect(api.offsets, [0, first]);

      tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('donate-masjid-search')), 'Masjid 04');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(api.calls.last.search, 'Masjid 04');
      expect(api.calls.last.offset, 0);
      expect(find.text('Masjid 040'), findsOneWidget);
      expect(find.text('Masjid 001'), findsNothing);
    });

    testWidgets('a page that fails to load keeps the rows and offers a retry', (tester) async {
      final api = _PagedApi(45)..failOffset = first;
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();
      await scrollToEnd(tester);

      expect(find.text(row(first)), findsOneWidget, reason: 'the rows already loaded stay');
      expect(find.byKey(const Key('donate-load-more-retry')), findsOneWidget);

      api.failOffset = null;
      await tester.tap(find.byKey(const Key('donate-load-more-retry')));
      await tester.pumpAndSettle();
      expect(api.offsets.last, first);
      expect(find.byKey(const Key('donate-load-more-retry')), findsNothing);
    });
  });

  group('Location, when it is allowed but not found yet', () {
    testWidgets('says it is looking, then offers to try again, and the retry works', (tester) async {
      final api = _FakeApi(status: LocationPermissionResult.granted)..positionFuture = Future.value(null);
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pumpAndSettle();

      expect(find.text('Masjid An-Noor'), findsOneWidget);
      expect(find.text('Couldn’t find your location'), findsOneWidget);
      expect(find.text('ALL MASJIDS · A–Z'), findsOneWidget);

      api.positionFuture = null;
      await tester.tap(find.byKey(const Key('donate-location-allow')));
      await tester.pumpAndSettle();
      expect(find.text('NEAREST TO YOU'), findsOneWidget);
      expect(find.byKey(const Key('donate-location-prompt')).hitTestable(), findsNothing);
    });

    testWidgets('while it is still looking the list says so', (tester) async {
      final pending = Completer<({double lat, double lng})?>();
      final api = _FakeApi(status: LocationPermissionResult.granted)..positionFuture = pending.future;
      await tester.pumpWidget(_host(_MasjidHarness(onPicked: (_) {}), api));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Finding your location…'), findsOneWidget);
      expect(find.text('Masjid An-Noor'), findsOneWidget, reason: 'the list does not wait for it');

      pending.complete((lat: 43.77, lng: -79.25));
      await tester.pumpAndSettle();
      expect(find.text('Finding your location…'), findsNothing);
      expect(find.text('NEAREST TO YOU'), findsOneWidget);
    });
  });

  group('Which fund?', () {
    testWidgets('payable funds first; an unavailable one explains instead of going on', (tester) async {
      final api = _FakeApi();
      final org = _org(
        1,
        'Masjid An-Noor',
        funds: const [
          CharityFund(id: 6, label: 'Weekend School', description: 'Classes', iconKey: 'education', currency: 'cad'),
          CharityFund(
            id: 2,
            label: 'Zakat Fund',
            description: 'Families',
            iconKey: 'zakat',
            isZakat: true,
            currency: 'cad',
            chargesEnabled: true,
          ),
          CharityFund(
            id: 3,
            label: 'Relief',
            description: 'Abroad',
            iconKey: 'general',
            currency: 'usd',
            chargesEnabled: true,
          ),
        ],
      );
      CharityFund? picked;
      var unavailable = 0;
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: DonateFundStep(org: org, onPicked: (f) => picked = f, onUnavailable: (_) => unavailable++),
          ),
          api,
        ),
      );
      await tester.pumpAndSettle();

      final y = [
        for (final id in [2, 3, 6]) tester.getTopLeft(find.byKey(ValueKey('fund-$id'))).dy,
      ];
      expect(y[0] < y[2] && y[1] < y[2], isTrue, reason: 'the coming-soon fund goes last');
      expect(find.text('Zakat-eligible'), findsOneWidget);
      expect(find.text('In USD'), findsOneWidget, reason: 'a fund in another currency says so');
      expect(find.text('In CAD'), findsNothing);
      expect(find.text('Coming soon'), findsOneWidget);

      await tester.ensureVisible(find.text('Weekend School'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekend School'));
      expect(unavailable, 1);
      expect(picked, isNull);
      await tester.ensureVisible(find.text('Zakat Fund'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zakat Fund'));
      expect(picked?.id, 2);
    });
  });

  group('The masjid on the fund question', () {
    const long =
        'A Westside Los Angeles centre near campus, with a student lounge, evening classes, a weekend '
        'Qur’an school, a food pantry on Sundays, a free legal clinic and a busy youth program that runs '
        'all through the summer holidays.';

    Widget hero(String? description) => SingleChildScrollView(
      child: MasjidHero(
        org: _org(1, 'Islamic Center of Westwood'),
        profile: _org(1, 'Islamic Center of Westwood', description: description),
      ),
    );

    testWidgets('has no Change button: the back arrow already goes back', (tester) async {
      await tester.pumpWidget(_host(hero('Short.'), _FakeApi()));
      await tester.pumpAndSettle();
      expect(find.text('Change'), findsNothing);
    });

    testWidgets('the name sits below the banner, never over the photo', (tester) async {
      await tester.pumpWidget(_host(hero('Short.'), _FakeApi()));
      await tester.pumpAndSettle();

      final bannerBottom = tester.getBottomLeft(find.byKey(const Key('masjid-hero-banner'))).dy;
      expect(tester.getTopLeft(find.text('Islamic Center of Westwood')).dy, greaterThanOrEqualTo(bannerBottom));
      expect(tester.getTopLeft(find.textContaining('1 Main St')).dy, greaterThanOrEqualTo(bannerBottom));
      // The logo is what rises into the banner.
      expect(tester.getTopLeft(find.byType(MasjidLogo)).dy, lessThan(bannerBottom));
    });

    testWidgets('the name stands under the logo at the card’s full width, not squeezed beside it', (tester) async {
      await tester.pumpWidget(_host(hero('Short.'), _FakeApi()));
      await tester.pumpAndSettle();

      final logo = find.byType(MasjidLogo);
      final name = find.text('Islamic Center of Westwood');
      expect(tester.getTopLeft(name).dy, greaterThanOrEqualTo(tester.getBottomLeft(logo).dy));
      expect(tester.getTopLeft(name).dx, lessThanOrEqualTo(tester.getTopLeft(logo).dx));
      expect(tester.getTopLeft(find.textContaining('1 Main St')).dy, greaterThan(tester.getBottomLeft(name).dy - 1));
    });

    testWidgets('a long description is cut to two lines with Read more, and opens in place', (tester) async {
      await tester.pumpWidget(_host(hero(long), _FakeApi()));
      await tester.pumpAndSettle();

      final collapsed = tester.getSize(find.byKey(const Key('masjid-hero-description'))).height;
      expect(find.text('Read more'), findsOneWidget);

      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('masjid-hero-description'))).height, greaterThan(collapsed));
      expect(find.text('Show less'), findsOneWidget);
      expect(find.text('Read more'), findsNothing);

      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('masjid-hero-description'))).height, collapsed);
    });

    testWidgets('a short description has nothing to expand', (tester) async {
      await tester.pumpWidget(_host(hero('A small, welcoming masjid.'), _FakeApi()));
      await tester.pumpAndSettle();
      expect(find.text('A small, welcoming masjid.'), findsOneWidget);
      expect(find.text('Read more'), findsNothing);
    });
  });

  group('How much?', () {
    testWidgets('quick amounts fill the number; weekly defaults to Friday', (tester) async {
      final api = _FakeApi();
      final controller = TextEditingController();
      final focus = FocusNode();
      var frequency = DonateFrequency.once;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: DonateAmountStep(
                org: _org(1, 'Masjid An-Noor'),
                fund: _org(1, 'x').funds.first,
                controller: controller,
                focusNode: focus,
                frequency: frequency,
                weeklyDay: DateTime.friday,
                monthlyTiming: 'beginning',
                onFrequency: (f) => setState(() => frequency = f),
                onWeeklyDay: (_) {},
                onMonthlyTiming: (_) {},
                onSubmit: () {},
              ),
            ),
          ),
          api,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('donate-quick-50')));
      await tester.pump();
      expect(controller.text, '50');

      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(find.text('Every Friday. Pause or stop anytime from Sadaqah.'), findsOneWidget);
    });
  });

  group('The flow', () {
    testWidgets('a masjid and a fund are answered by a tap; the amount needs Continue', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            charitySearchApiProvider.overrideWithValue(_FakeApi()),
            primaryCurrencyProvider.overrideWithValue('CAD'),
          ],
          child: MaterialApp(theme: NafiaTheme.light, home: const MasjidSelectionScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 of 4'), findsOneWidget);
      expect(find.byKey(const Key('donate-next')), findsNothing, reason: 'no button on a tap-to-answer question');

      await tester.tap(find.text('Masjid An-Noor'));
      await tester.pumpAndSettle();
      expect(find.text('Which fund?'), findsOneWidget);
      expect(find.text('2 of 4'), findsOneWidget);

      await tester.tap(find.text('General Fund'));
      await tester.pumpAndSettle();
      expect(find.text('How much?'), findsOneWidget);
      final next = find.byKey(const Key('donate-next'));
      expect(tester.widget<ElevatedButton>(next).onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('donate-quick-25')));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(next).onPressed, isNotNull);

      // Back goes to the previous question, not out of the flow.
      await tester.tap(find.byType(HeaderBackButton));
      await tester.pumpAndSettle();
      expect(find.text('Which fund?'), findsOneWidget);
    });
  });

  group('Review and give', () {
    Widget review({List<SavedPaymentMethod> cards = const []}) => SingleChildScrollView(
      child: DonateReviewStep(
        org: _org(1, 'Masjid An-Noor'),
        fund: _org(1, 'x').funds.first,
        scheduleLabel: 'Every Friday',
        donationCents: 2500,
        feeCents: 0,
        currency: 'cad',
        recurring: true,
        paymentMethods: cards,
        paymentMethodsLoading: false,
        selectedPaymentMethodId: cards.isEmpty ? null : cards.first.paymentMethodId,
        onSelectPaymentMethod: (_) {},
        onAddCard: () {},
        coverFee: false,
        onToggleCoverFee: () {},
        quote: null,
        quoteLoading: false,
        quoteFailed: false,
        onRetryQuote: () {},
        onChangeFund: () {},
        onChangeAmount: () {},
      ),
    );

    testWidgets('says what will happen, in words', (tester) async {
      await tester.pumpWidget(_host(review(), _FakeApi()));
      await tester.pumpAndSettle();
      expect(find.text('General Fund'), findsOneWidget);
      expect(find.text('Every Friday'), findsOneWidget);
      expect(find.textContaining('25.00 CAD'), findsWidgets);
      expect(find.text('Charged each time'), findsOneWidget);
      expect(find.text('Add a card to give'), findsOneWidget, reason: 'no saved card: adding one is the way forward');
    });

    /// The review step with a server quote: [platformFee] is what the fund's platform fee comes to on this
    /// gift, [covered] what the donor adds when they cover it.
    Widget reviewWithQuote({required int platformFee, int covered = 0, bool cover = false}) => SingleChildScrollView(
      child: DonateReviewStep(
        org: _org(1, 'Masjid An-Noor'),
        fund: _org(1, 'x').funds.first,
        scheduleLabel: 'One time',
        donationCents: 5000,
        feeCents: covered,
        currency: 'cad',
        recurring: false,
        paymentMethods: const [],
        paymentMethodsLoading: false,
        selectedPaymentMethodId: null,
        onSelectPaymentMethod: (_) {},
        onAddCard: () {},
        coverFee: cover,
        onToggleCoverFee: () {},
        quote: DonationQuote(
          enteredAmount: 5000,
          enteredCurrency: 'cad',
          chargeAmount: 5000 + covered,
          chargeCurrency: 'cad',
          processingFeeAmount: 175,
          platformFeeAmount: platformFee,
          fundReceivesAmount: cover ? 5000 : 5000 - platformFee,
          processingFeeCoveredByPlatform: true,
          coveredFeeAmount: covered,
        ),
        quoteLoading: false,
        quoteFailed: false,
        onRetryQuote: () {},
        onChangeFund: () {},
        onChangeAmount: () {},
      ),
    );

    testWidgets('the platform fee comes off the masjid’s share unless the donor covers it', (tester) async {
      await tester.pumpWidget(_host(reviewWithQuote(platformFee: 175), _FakeApi()));
      await tester.pumpAndSettle();

      expect(find.text('Cover the platform fee'), findsOneWidget);
      expect(find.textContaining('comes out of the masjid’s share'), findsOneWidget);
      expect(find.text('Platform fee'), findsOneWidget);
      expect(find.textContaining('from the masjid’s share'), findsNothing);
      expect(find.text('−\$1.75'), findsOneWidget);
      // What the fee is lives behind the (i), not in a paragraph under the figures.
      expect(find.textContaining('covers Nafia and card processing'), findsNothing);
      await tester.tap(find.byKey(const Key('donate-platform-fee-info')));
      await tester.pumpAndSettle();
      expect(find.text('The platform fee covers Nafia and card processing by Stripe.'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text('The platform fee covers Nafia and card processing by Stripe.'), findsNothing);
      // The old, wrong story: that Nafia covers the card fee or keeps nothing.
      expect(find.textContaining('Nafia covers it'), findsNothing);
      expect(find.textContaining('keeps nothing'), findsNothing);
    });

    testWidgets('covering it puts the fee on top of the charge and keeps the masjid whole', (tester) async {
      await tester.pumpWidget(_host(reviewWithQuote(platformFee: 180, covered: 180, cover: true), _FakeApi()));
      await tester.pumpAndSettle();

      expect(find.text('Platform fee'), findsOneWidget);
      expect(find.text('+\$1.80'), findsOneWidget);
      expect(find.text('−\$1.75'), findsNothing);
      expect(find.textContaining('You add \$1.80 so the masjid receives the full \$50.00'), findsOneWidget);
      expect(find.textContaining('\$51.80'), findsWidgets);
    });

    testWidgets('a fund with no platform fee has nothing to cover and says so', (tester) async {
      await tester.pumpWidget(_host(reviewWithQuote(platformFee: 0), _FakeApi()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('donate-cover-fee')), findsNothing);
      expect(find.textContaining('no platform fee on this fund'), findsOneWidget);
    });

    testWidgets('lists saved cards with the chosen one marked', (tester) async {
      const card = SavedPaymentMethod(
        paymentMethodId: 'pm_1',
        brand: 'visa',
        last4: '4242',
        expMonth: 8,
        expYear: 2028,
      );
      await tester.pumpWidget(_host(review(cards: const [card]), _FakeApi()));
      await tester.pumpAndSettle();
      expect(find.text('Visa •••• 4242'), findsOneWidget);
      expect(find.text('Expires 08/28'), findsOneWidget);
      expect(find.text('Add a card'), findsOneWidget);
    });
  });
}
