import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/providers/donor_profile_provider.dart';
import 'package:nafia/services/api_service.dart';

class _Api extends DonorProfileApi {
  _Api({this.response, this.fail = false});
  final DonorProfileResponse? response;
  final bool fail;
  int fetches = 0;

  @override
  Future<DonorProfileResponse> fetch() async {
    fetches++;
    if (fail) throw Exception('offline');
    return response!;
  }
}

const _profile = DonorProfile(
  firstName: 'Aisha', lastName: 'Rahman', addressLine1: '20 Bay Street', city: 'Toronto', region: 'ON',
  postalCode: 'M5J 2N8', country: 'CA',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Requests carry the session token, read from the keychain: an empty one here.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
  });

  group('a donation the server refuses for want of receipt details', () {
    test('428 donor_profile_required becomes a typed exception', () async {
      final client = MockClient(
        (_) async => http.Response('{"error":"Add your legal name and mailing address to give.","code":"donor_profile_required"}', 428),
      );
      await http.runWithClient(() async {
        await expectLater(
          SadaqahApi.createDonation(amount: 500, paymentMethodId: 'pm_1'),
          throwsA(isA<DonorProfileRequiredException>()),
        );
      }, () => client);
    });

    test('a 428 without that code is an ordinary failure', () async {
      final client = MockClient((_) async => http.Response('{"error":"nope"}', 428));
      await http.runWithClient(() async {
        await expectLater(
          SadaqahApi.createDonation(amount: 500, paymentMethodId: 'pm_1'),
          throwsA(isNot(isA<DonorProfileRequiredException>())),
        );
      }, () => client);
    });

    test('round-up setup gets the same typed answer', () async {
      final client = MockClient((_) async => http.Response('{"error":"x","code":"donor_profile_required"}', 428));
      await http.runWithClient(() async {
        await expectLater(
          RoundUpsApi.configureRoundUps(
            accountIds: ['a1'],
            allocations: [(fundId: 1, percent: 100.0)],
            paymentMethodId: 'pm_1',
          ),
          throwsA(isA<DonorProfileRequiredException>()),
        );
      }, () => client);
    });
  });

  group('ensureDonorDetails', () {
    Future<bool?> run(WidgetTester tester, _Api api, {bool saveInForm = false}) async {
      bool? result;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () async => result = await ensureDonorDetails(context, ref),
                child: const Text('GIVE'),
              ),
            ),
          ),
          GoRoute(
            path: '/donor-details',
            builder: (context, _) => TextButton(onPressed: () => context.pop(saveInForm), child: const Text('FORM')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [donorProfileApiProvider.overrideWithValue(api)],
          child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
        ),
      );
      await tester.tap(find.text('GIVE'));
      await tester.pumpAndSettle();
      if (find.text('FORM').evaluate().isNotEmpty) {
        await tester.tap(find.text('FORM'));
        await tester.pumpAndSettle();
      }
      return result;
    }

    testWidgets('a donor who has the details goes straight on', (tester) async {
      final api = _Api(response: const DonorProfileResponse(complete: true, profile: _profile));
      expect(await run(tester, api), isTrue);
      expect(find.text('FORM'), findsNothing);
    });

    testWidgets('a donor without them is asked, and giving goes on only if they save', (tester) async {
      expect(await run(tester, _Api(response: const DonorProfileResponse(complete: false)), saveInForm: true), isTrue);
      expect(await run(tester, _Api(response: const DonorProfileResponse(complete: false))), isFalse);
    });

    testWidgets('a failed lookup never traps the donor: the server enforces it itself', (tester) async {
      expect(await run(tester, _Api(fail: true)), isTrue);
    });
  });

  test('the notifier loads once per session', () async {
    final api = _Api(response: const DonorProfileResponse(complete: true, profile: _profile));
    final c = ProviderContainer(overrides: [donorProfileApiProvider.overrideWithValue(api)]);
    addTearDown(c.dispose);
    final n = c.read(donorProfileProvider.notifier);

    await n.ensureLoaded();
    await n.ensureLoaded();

    expect(api.fetches, 1);
    expect(c.read(donorProfileProvider).complete, isTrue);

    n.reset();
    expect(c.read(donorProfileProvider).loaded, isFalse);
  });
}
