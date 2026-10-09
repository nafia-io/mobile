import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/services/store_billing.dart';

class _FakeStore implements StoreBilling {
  _FakeStore({this.cancel = false});
  final bool cancel;
  final bought = <String>[];
  final finished = <String>[];

  @override
  Future<StoreReceipt> buy({required String productId, required String userId}) async {
    if (cancel) throw const StorePurchaseCanceled();
    bought.add(productId);
    return const StoreReceipt(provider: 'APPLE', token: 'txn-1');
  }

  @override
  Future<List<StoreReceipt>> restore({required String productId, required String userId}) async =>
      const [StoreReceipt(provider: 'APPLE', token: 'txn-old')];

  @override
  Future<void> finish(StoreReceipt receipt) async => finished.add(receipt.token);
}

Offering _offering({required bool mock, String? productId}) => Offering(
  planId: 'nafia_monthly',
  priceCents: 499,
  currency: 'USD',
  periodDays: 30,
  trialEnabled: true,
  trialDays: 7,
  provider: mock ? 'mock' : 'APPLE',
  productId: productId,
  mock: mock,
);

void main() {
  final active = SubscriptionState(
    status: SubscriptionStatus.trialing,
    currentPeriodEnd: DateTime.utc(2030),
    unknown: false,
  );

  (ProviderContainer, List<Map<String, String?>>) setUp(Offering offering, _FakeStore store) {
    final container = ProviderContainer(
      overrides: [storeBillingProvider.overrideWithValue(store)],
    );
    final calls = <Map<String, String?>>[];
    final notifier = container.read(subscriptionProvider.notifier);
    notifier.offeringApi = () async => offering;
    notifier.purchaseApi = ({String? provider, String? token}) async {
      calls.add({'provider': provider, 'token': token});
      return active;
    };
    return (container, calls);
  }

  test('under the mock provider the server grants it, and no store is opened', () async {
    final store = _FakeStore();
    final (c, calls) = setUp(_offering(mock: true), store);
    addTearDown(c.dispose);

    await c.read(subscriptionProvider.notifier).purchase();

    expect(store.bought, isEmpty);
    expect(calls, [{'provider': null, 'token': null}]);
    expect(c.read(subscriptionProvider).status, SubscriptionStatus.trialing);
  });

  test('with a store, the store sells it, the server verifies it, then it is finished', () async {
    final store = _FakeStore();
    final (c, calls) = setUp(_offering(mock: false, productId: 'nafia_monthly'), store);
    addTearDown(c.dispose);

    await c.read(subscriptionProvider.notifier).purchase();

    expect(store.bought, ['nafia_monthly']);
    expect(calls, [{'provider': 'APPLE', 'token': 'txn-1'}]);
    expect(store.finished, ['txn-1']);
  });

  test('closing the store sheet is not an error and records nothing', () async {
    final store = _FakeStore(cancel: true);
    final (c, calls) = setUp(_offering(mock: false, productId: 'nafia_monthly'), store);
    addTearDown(c.dispose);

    await expectLater(
      c.read(subscriptionProvider.notifier).purchase(),
      throwsA(isA<StorePurchaseCanceled>()),
    );
    expect(calls, isEmpty);
    expect(c.read(subscriptionProvider).error, isNull);
    expect(c.read(subscriptionProvider).isLoading, isFalse);
  });

  test('restoring hands every owned purchase to the server', () async {
    final store = _FakeStore();
    final (c, calls) = setUp(_offering(mock: false, productId: 'nafia_monthly'), store);
    addTearDown(c.dispose);

    expect(await c.read(subscriptionProvider.notifier).restore(), isTrue);
    expect(calls, [{'provider': 'APPLE', 'token': 'txn-old'}]);
    expect(store.finished, ['txn-old']);
  });
}
