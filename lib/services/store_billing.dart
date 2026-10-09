import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// The user closed the store's sheet. Not an error worth a message.
class StorePurchaseCanceled implements Exception {
  const StorePurchaseCanceled();
  @override
  String toString() => 'StorePurchaseCanceled';
}

/// The store could not sell the subscription (unavailable, product not found, declined).
class StorePurchaseFailed implements Exception {
  final String message;
  const StorePurchaseFailed(this.message);
  @override
  String toString() => 'StorePurchaseFailed: $message';
}

/// What the server needs to verify a store purchase: `provider` is `APPLE` or
/// `GOOGLE`, `token` the App Store transaction id or the Play purchase token.
class StoreReceipt {
  final String provider;
  final String token;
  final PurchaseDetails? _details;

  const StoreReceipt({
    required this.provider,
    required this.token,
    PurchaseDetails? details,
  }) : _details = details;
}

/// The store side of a subscription purchase — a seam so the notifier can be
/// tested without StoreKit or Play Billing.
abstract class StoreBilling {
  /// Buys [productId] for [userId] and returns what the server must verify. The
  /// purchase is not finished until [finish] is called, which happens only once
  /// the server has recorded it — so a crash in between is redelivered by the
  /// store on the next launch rather than lost.
  Future<StoreReceipt> buy({required String productId, required String userId});

  /// Purchases this Apple ID / Google account already owns for [productId].
  Future<List<StoreReceipt>> restore({
    required String productId,
    required String userId,
  });

  Future<void> finish(StoreReceipt receipt);
}

/// [StoreBilling] over the `in_app_purchase` plugin (StoreKit on iOS, Play
/// Billing on Android).
///
/// The user's id rides on the purchase (`applicationUserName` → Apple's
/// `appAccountToken`, Play's `obfuscatedAccountId`), which is how the server ties
/// a store notification to the account and refuses someone else's purchase.
class InAppPurchaseStoreBilling implements StoreBilling {
  InAppPurchaseStoreBilling([InAppPurchase? iap])
    : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  static String get providerId => Platform.isIOS ? 'APPLE' : 'GOOGLE';

  @override
  Future<StoreReceipt> buy({
    required String productId,
    required String userId,
  }) async {
    if (!await _iap.isAvailable()) {
      throw const StorePurchaseFailed('The store is not available right now.');
    }
    final response = await _iap.queryProductDetails({productId});
    if (response.error != null || response.productDetails.isEmpty) {
      throw StorePurchaseFailed(
        response.error?.message ?? 'The subscription is not available.',
      );
    }
    final product = _pick(response.productDetails);

    final completer = Completer<StoreReceipt>();
    late final StreamSubscription<List<PurchaseDetails>> sub;
    sub = _iap.purchaseStream.listen(
      (updates) {
        for (final p in updates.where((p) => p.productID == productId)) {
          switch (p.status) {
            case PurchaseStatus.purchased:
            case PurchaseStatus.restored:
              if (!completer.isCompleted) completer.complete(_receiptOf(p));
            case PurchaseStatus.canceled:
              if (!completer.isCompleted) {
                completer.completeError(const StorePurchaseCanceled());
              }
            case PurchaseStatus.error:
              if (!completer.isCompleted) {
                completer.completeError(
                  StorePurchaseFailed(
                    p.error?.message ?? 'The purchase did not go through.',
                  ),
                );
              }
            case PurchaseStatus.pending:
              break;
          }
        }
      },
      onError: (Object e) {
        if (!completer.isCompleted) {
          completer.completeError(StorePurchaseFailed('$e'));
        }
      },
    );
    try {
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: userId,
        ),
      );
      if (!started) throw const StorePurchaseFailed('The store did not open.');
      return await completer.future;
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<List<StoreReceipt>> restore({
    required String productId,
    required String userId,
  }) async {
    if (!await _iap.isAvailable()) return const [];
    final found = <StoreReceipt>[];
    final sub = _iap.purchaseStream.listen((updates) {
      for (final p in updates) {
        if (p.productID == productId &&
            (p.status == PurchaseStatus.restored ||
                p.status == PurchaseStatus.purchased)) {
          found.add(_receiptOf(p));
        }
      }
    });
    try {
      await _iap.restorePurchases(applicationUserName: userId);
      // Restored purchases arrive on the stream shortly after the call returns.
      await Future<void>.delayed(const Duration(seconds: 2));
      return found;
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> finish(StoreReceipt receipt) async {
    final details = receipt._details;
    if (details != null && details.pendingCompletePurchase) {
      await _iap.completePurchase(details);
    }
  }

  /// On Android every offer of the subscription is its own entry, and Play lists
  /// only the offers this account may take — so an entry with an offer id is the
  /// free trial when it is still available, and the base plan otherwise.
  ProductDetails _pick(List<ProductDetails> all) {
    final play = all.whereType<GooglePlayProductDetails>().toList();
    if (play.isEmpty) return all.first;
    for (final p in play) {
      final i = p.subscriptionIndex;
      final offers = p.productDetails.subscriptionOfferDetails;
      if (i != null && offers != null && offers[i].offerId != null) return p;
    }
    return play.first;
  }

  /// iOS: the transaction id (the server asks Apple for it). Android: the purchase token.
  StoreReceipt _receiptOf(PurchaseDetails p) => StoreReceipt(
    provider: providerId,
    token: Platform.isIOS
        ? (p.purchaseID ?? '')
        : p.verificationData.serverVerificationData,
    details: p,
  );
}

final storeBillingProvider = Provider<StoreBilling>(
  (ref) => InAppPurchaseStoreBilling(),
);
