import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/providers/donor_profile_provider.dart';
import 'package:nafia/screens/donor_details_screen.dart';

class _FakeApi extends DonorProfileApi {
  DonorProfileResponse initial = const DonorProfileResponse(
    complete: false,
    suggestedFirstName: 'Aisha',
    suggestedLastName: 'Rahman',
  );
  List<AddressSuggestion> suggestions = const [
    AddressSuggestion(id: 'p1', primary: '20 Bay Street', secondary: 'Toronto, ON M5J 2N8'),
  ];
  PostalAddress picked = const PostalAddress(
    addressLine1: '20 Bay Street', city: 'Toronto', region: 'ON', postalCode: 'M5J 2N8', country: 'CA', placeId: 'p1',
  );
  AddressCheck check = const AddressCheck(verdict: AddressVerdict.confirmed);
  bool suggestFails = false;

  final suggestQueries = <String>[];
  final validated = <PostalAddress>[];
  PostalAddress? savedAddress;
  String? savedFirst;
  String? savedLast;
  String? savedInitial;
  bool? savedConfirmNoUnit;
  bool? savedConfirmAsEntered;

  @override
  Future<DonorProfileResponse> fetch() async => initial;

  @override
  Future<List<AddressSuggestion>> suggest({required String query, required String session, String? country}) async {
    suggestQueries.add('$query|$country');
    if (suggestFails) throw Exception('down');
    return suggestions;
  }

  @override
  Future<PostalAddress> details({required String id, required String session}) async => picked;

  @override
  Future<AddressCheck> validate(PostalAddress address) async {
    validated.add(address);
    return check;
  }

  @override
  Future<DonorProfile> save({
    required String firstName,
    String? middleInitial,
    required String lastName,
    required PostalAddress address,
    bool confirmNoUnit = false,
    bool confirmAsEntered = false,
  }) async {
    savedConfirmAsEntered = confirmAsEntered;
    savedFirst = firstName;
    savedLast = lastName;
    savedInitial = middleInitial;
    savedAddress = address;
    savedConfirmNoUnit = confirmNoUnit;
    return DonorProfile(
      firstName: firstName, middleInitial: middleInitial, lastName: lastName, addressLine1: address.addressLine1,
      addressLine2: address.addressLine2, city: address.city, region: address.region, postalCode: address.postalCode,
      country: address.country,
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _FakeApi api;
  bool? result;
  var popped = false;

  Future<void> pump(WidgetTester tester, {bool addressSearch = true}) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api = _FakeApi();
    if (!addressSearch) {
      api.initial = const DonorProfileResponse(
        complete: false,
        suggestedFirstName: 'Aisha',
        suggestedLastName: 'Rahman',
        addressSearch: false,
      );
    }
    result = null;
    popped = false;
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
        GoRoute(
          path: '/donor',
          pageBuilder: (_, _) => const MaterialPage(fullscreenDialog: true, child: DonorDetailsScreen()),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [donorProfileApiProvider.overrideWithValue(api)],
        child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    router.push<bool>('/donor').then((v) {
      result = v;
      popped = true;
    });
    await tester.pumpAndSettle();
  }

  /// The "saved" toast owns a 4s timer; let it finish so the test ends with nothing pending.
  Future<void> letToastGo(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> confirmName(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('donor-legal-confirm')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('donor-next')));
    await tester.pumpAndSettle();
  }

  testWidgets('the name is prefilled from the account and must be confirmed as legal', (tester) async {
    await pump(tester);

    expect(find.text('Your legal name'), findsOneWidget);
    expect((tester.widget<TextField>(find.descendant(of: find.byKey(const Key('donor-first-name')), matching: find.byType(TextField)))).controller!.text, 'Aisha');
    // Continue is held until they say it is their legal name.
    final next = find.byKey(const Key('donor-next'));
    expect(tester.widget<ElevatedButton>(next).onPressed, isNull);
    expect(find.textContaining('This matters'), findsOneWidget);

    await tester.tap(find.byKey(const Key('donor-legal-confirm')));
    await tester.pump();
    expect(tester.widget<ElevatedButton>(next).onPressed, isNotNull);
  });

  testWidgets('a name with a digit in it holds Continue even when confirmed', (tester) async {
    await pump(tester);
    await tester.enterText(
      find.descendant(of: find.byKey(const Key('donor-last-name')), matching: find.byType(TextField)),
      'R4hman',
    );
    await tester.tap(find.byKey(const Key('donor-legal-confirm')));
    await tester.pump();

    expect(tester.widget<ElevatedButton>(find.byKey(const Key('donor-next'))).onPressed, isNull);
  });

  testWidgets('searching, picking a suggestion and saving stores the verified address', (tester) async {
    await pump(tester);
    await confirmName(tester);
    expect(find.text('Your mailing address'), findsOneWidget);
    // Nothing can be saved until an address is verified.
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('address-search')), '20 bay');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.suggestQueries, ['20 bay|CA']);
    expect(find.byKey(const Key('address-suggestion-p1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('address-suggestion-p1')));
    await tester.pumpAndSettle();
    expect(api.validated.single.addressLine1, '20 Bay Street');
    expect(find.byKey(const Key('address-confirmed')), findsOneWidget);
    expect(find.text('Address verified'), findsOneWidget);

    await tester.enterText(
      find.descendant(of: find.byKey(const Key('address-unit')), matching: find.byType(TextField)),
      'Unit 1204',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();

    expect(api.savedFirst, 'Aisha');
    expect(api.savedLast, 'Rahman');
    expect(api.savedAddress!.addressLine2, 'Unit 1204');
    expect(api.savedAddress!.postalCode, 'M5J 2N8');
    expect(popped, isTrue);
    expect(result, isTrue);
    await letToastGo(tester);
  });

  testWidgets('a tidied address is shown back, and only the one the server proposed is saved', (tester) async {
    await pump(tester);
    api.check = const AddressCheck(
      verdict: AddressVerdict.corrected,
      address: PostalAddress(
        addressLine1: '20 Bay St', city: 'Toronto', region: 'ON', postalCode: 'M5J 2N8', country: 'CA',
      ),
    );
    await confirmName(tester);
    await tester.enterText(find.byKey(const Key('address-search')), '20 bay');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-suggestion-p1')));
    await tester.pumpAndSettle();

    expect(find.textContaining('We tidied that address'), findsOneWidget);
    expect(find.text('20 Bay St'), findsOneWidget);
    // Not saveable until they accept it.
    expect(find.byKey(const Key('address-save')).evaluate().isNotEmpty, isTrue);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('address-use-suggestion')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();

    expect(api.savedAddress!.addressLine1, '20 Bay St');
    await letToastGo(tester);
  });

  testWidgets('a building with units needs one, or an explicit "no unit"', (tester) async {
    await pump(tester);
    api.check = const AddressCheck(
      verdict: AddressVerdict.needsUnit,
      address: PostalAddress(addressLine1: '20 Bay Street', city: 'Toronto', region: 'ON', postalCode: 'M5J 2N8', country: 'CA'),
      message: 'This building has several units.',
    );
    await confirmName(tester);
    await tester.enterText(find.byKey(const Key('address-search')), '20 bay');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-suggestion-p1')));
    await tester.pumpAndSettle();

    expect(find.textContaining('several units'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('address-no-unit')));
    await tester.pump();
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();
    expect(api.savedConfirmNoUnit, isTrue);
    await letToastGo(tester);
  });

  testWidgets('an address that cannot be confirmed lands on the manual form with the reason', (tester) async {
    await pump(tester);
    api.check = const AddressCheck(verdict: AddressVerdict.unconfirmed, message: 'We couldn’t confirm that address.');
    await confirmName(tester);
    await tester.enterText(find.byKey(const Key('address-search')), '20 bay');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-suggestion-p1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('manual-line1')), findsOneWidget);
    expect(find.byKey(const Key('manual-error')), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNull);
  });

  testWidgets('a manual address is checked locally first, then by the server', (tester) async {
    await pump(tester);
    await confirmName(tester);
    await tester.tap(find.byKey(const Key('address-manual-link')));
    await tester.pumpAndSettle();

    // A bad postal code never costs a request.
    await tester.enterText(find.descendant(of: find.byKey(const Key('manual-line1')), matching: find.byType(TextField)), '20 Bay Street');
    await tester.enterText(find.descendant(of: find.byKey(const Key('manual-city')), matching: find.byType(TextField)), 'Toronto');
    await tester.enterText(find.descendant(of: find.byKey(const Key('manual-postal')), matching: find.byType(TextField)), '12345');
    await tester.tap(find.byKey(const Key('address-check')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manual-error')), findsOneWidget);
    expect(api.validated, isEmpty);
  });

  testWidgets('address search that fails says so and offers the manual way', (tester) async {
    await pump(tester);
    api.suggestFails = true;
    await confirmName(tester);
    await tester.enterText(find.byKey(const Key('address-search')), '20 bay');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.textContaining('Address search isn’t available'), findsOneWidget);
    expect(find.byKey(const Key('address-manual-link')), findsOneWidget);
  });

  testWidgets('switching country searches that country', (tester) async {
    await pump(tester);
    await confirmName(tester);
    await tester.tap(find.text('US'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('address-search')), '350 fifth');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(api.suggestQueries.single, '350 fifth|US');
  });

  Future<void> typeManual(WidgetTester tester, {String line1 = '20 bay street', String city = 'toronto', String postal = 'm5j2n8'}) async {
    TextField field(String key) =>
        tester.widget<TextField>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)));
    await tester.enterText(find.descendant(of: find.byKey(const Key('manual-line1')), matching: find.byType(TextField)), line1);
    await tester.enterText(find.descendant(of: find.byKey(const Key('manual-city')), matching: find.byType(TextField)), city);
    await tester.tap(find.byKey(const Key('manual-region')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ontario').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byKey(const Key('manual-postal')), matching: find.byType(TextField)), postal);
    await tester.pump();
    expect(field('manual-postal').controller!.text, anyOf('M5J 2N8', postal));
  }

  testWidgets('when addresses are typed in, the form opens directly and the postal code formats itself', (tester) async {
    await pump(tester, addressSearch: false);
    await confirmName(tester);

    expect(find.byKey(const Key('address-search')), findsNothing);
    expect(find.byKey(const Key('address-manual-link')), findsNothing);
    expect(find.byKey(const Key('manual-line1')), findsOneWidget);

    await typeManual(tester);
    final postal = tester.widget<TextField>(
      find.descendant(of: find.byKey(const Key('manual-postal')), matching: find.byType(TextField)),
    );
    expect(postal.controller!.text, 'M5J 2N8');
    expect(find.text('Review address'), findsOneWidget);
  });

  testWidgets('a typed address is saved only after the donor vouches for it', (tester) async {
    await pump(tester, addressSearch: false);
    api.check = const AddressCheck(
      verdict: AddressVerdict.corrected,
      address: PostalAddress(addressLine1: '20 Bay Street', city: 'Toronto', region: 'ON', postalCode: 'M5J 2N8', country: 'CA'),
    );
    await confirmName(tester);
    await typeManual(tester);
    await tester.tap(find.byKey(const Key('address-check')));
    await tester.pumpAndSettle();
    // The server tidied it: accept the tidy version first.
    await tester.tap(find.byKey(const Key('address-use-suggestion')));
    await tester.pumpAndSettle();

    expect(find.text('Address checked'), findsOneWidget);
    expect(find.text('Address verified'), findsNothing);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('address-attest')));
    await tester.pump();
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();
    expect(api.savedAddress!.addressLine1, '20 Bay Street');
    expect(api.savedConfirmAsEntered, isFalse);
    await letToastGo(tester);
  });

  testWidgets('a postal code from another province is flagged and can be confirmed or fixed', (tester) async {
    await pump(tester, addressSearch: false);
    api.check = const AddressCheck(
      verdict: AddressVerdict.looksWrong,
      address: PostalAddress(addressLine1: '20 Bay Street', city: 'Toronto', region: 'ON', postalCode: 'M5J 2N8', country: 'CA'),
      message: 'That postal code is usually in ON, not QC.',
    );
    await confirmName(tester);
    await typeManual(tester);
    await tester.tap(find.byKey(const Key('address-check')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('address-looks-wrong')), findsOneWidget);
    expect(find.textContaining('usually in ON'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('address-save'))).onPressed, isNull);

    // Fix it: back on the form with what was typed still there.
    await tester.tap(find.byKey(const Key('address-edit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manual-line1')), findsOneWidget);
    final line1 = tester.widget<TextField>(
      find.descendant(of: find.byKey(const Key('manual-line1')), matching: find.byType(TextField)),
    );
    expect(line1.controller!.text, '20 Bay Street');

    // Or vouch for it as entered.
    await tester.tap(find.byKey(const Key('address-check')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-confirm-as-entered')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('address-attest')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('address-save')));
    await tester.pumpAndSettle();

    expect(api.savedConfirmAsEntered, isTrue);
    await letToastGo(tester);
  });
}
