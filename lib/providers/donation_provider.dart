import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/donation.dart';
import '../models/stripe_setup_session.dart';
import '../services/api_service.dart';

class DonationState {
  final bool isLoading;
  final bool
  paymentStatusChecked; // true once checkPaymentStatus has completed this app session
  final bool hasPaymentMethod;
  final List<SavedPaymentMethod> paymentMethods;
  final String? selectedPaymentMethodId;
  final String? error;
  final DonationResponse? lastDonation;
  final List<DonationResponse> recentDonations;
  final List<RecurringDonation> recurringDonations;

  const DonationState({
    this.isLoading = false,
    this.paymentStatusChecked = false,
    this.hasPaymentMethod = false,
    this.paymentMethods = const [],
    this.selectedPaymentMethodId,
    this.error,
    this.lastDonation,
    this.recentDonations = const [],
    this.recurringDonations = const [],
  });

  SavedPaymentMethod? get selectedPaymentMethod => paymentMethods
      .where((m) => m.paymentMethodId == selectedPaymentMethodId)
      .firstOrNull;

  DonationState copyWith({
    bool? isLoading,
    bool? paymentStatusChecked,
    bool? hasPaymentMethod,
    List<SavedPaymentMethod>? paymentMethods,
    String? selectedPaymentMethodId,
    String? clearSelectedPaymentMethodId, // pass anything to nullify
    String? error,
    DonationResponse? lastDonation,
    List<DonationResponse>? recentDonations,
    List<RecurringDonation>? recurringDonations,
  }) => DonationState(
    isLoading: isLoading ?? this.isLoading,
    paymentStatusChecked: paymentStatusChecked ?? this.paymentStatusChecked,
    hasPaymentMethod: hasPaymentMethod ?? this.hasPaymentMethod,
    paymentMethods: paymentMethods ?? this.paymentMethods,
    selectedPaymentMethodId: clearSelectedPaymentMethodId != null
        ? null
        : (selectedPaymentMethodId ?? this.selectedPaymentMethodId),
    error: error,
    lastDonation: lastDonation ?? this.lastDonation,
    recentDonations: recentDonations ?? this.recentDonations,
    recurringDonations: recurringDonations ?? this.recurringDonations,
  );
}

class DonationNotifier extends Notifier<DonationState> {
  @override
  DonationState build() => const DonationState();

  /// Loads saved payment methods directly from Stripe (the source of truth —
  /// no longer gated behind the `/payment-status` boolean, which could desync
  /// from what's actually attached). Cached for the app session: once checked,
  /// subsequent calls are no-ops unless [force] is set (e.g. after adding a
  /// new card).
  Future<void> checkPaymentStatus({bool force = false}) async {
    if (state.paymentStatusChecked && !force) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final methods = await ApiService.fetchPaymentMethods();
      final defaultId = methods.isNotEmpty
          ? methods.first.paymentMethodId
          : null;
      state = state.copyWith(
        isLoading: false,
        paymentStatusChecked: true,
        hasPaymentMethod: methods.isNotEmpty,
        paymentMethods: methods,
        selectedPaymentMethodId: defaultId,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void selectPaymentMethod(String paymentMethodId) {
    state = state.copyWith(selectedPaymentMethodId: paymentMethodId);
  }

  Future<bool> confirmSetup(String setupIntentId) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await ApiService.confirmStripeSetup(setupIntentId);
      // Re-fetch the full payment methods list now that a new one was added
      final methods = await ApiService.fetchPaymentMethods();
      final defaultId = methods.isNotEmpty
          ? methods.first.paymentMethodId
          : null;
      state = state.copyWith(
        isLoading: false,
        paymentStatusChecked: true,
        hasPaymentMethod: true,
        paymentMethods: methods,
        selectedPaymentMethodId: defaultId,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> donate({
    required int amountCents,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final result = await ApiService.createDonation(
        amount: amountCents,
        currency: currency,
        paymentMethodId: state.selectedPaymentMethodId,
        charityOrganizationId: charityOrganizationId,
        fundId: fundId,
        fundLabel: fundLabel,
      );
      state = state.copyWith(isLoading: false, lastDonation: result);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Creates a Stripe PaymentIntent for a freshly-entered card (client presents
  /// the PaymentSheet with the returned client secret). [savePaymentMethod]
  /// controls whether Stripe attaches the card to the customer for reuse.
  Future<StripePaymentIntentSession?> createPaymentIntent({
    required int amountCents,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
    required bool savePaymentMethod,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final session = await ApiService.createPaymentIntent(
        amount: amountCents,
        currency: currency,
        charityOrganizationId: charityOrganizationId,
        fundId: fundId,
        fundLabel: fundLabel,
        savePaymentMethod: savePaymentMethod,
      );
      state = state.copyWith(isLoading: false);
      return session;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Call after the Stripe PaymentSheet reports success for a PaymentIntent
  /// created via [createPaymentIntent]. Refreshes saved payment methods when
  /// the card was saved, so it shows up immediately on the next donation.
  Future<bool> confirmPaymentIntent(
    String paymentIntentId, {
    required bool cardWasSaved,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final result = await ApiService.confirmPaymentIntent(paymentIntentId);
      if (cardWasSaved) {
        final methods = await ApiService.fetchPaymentMethods();
        final defaultId = methods.isNotEmpty
            ? methods.first.paymentMethodId
            : null;
        state = state.copyWith(
          isLoading: false,
          paymentStatusChecked: true,
          lastDonation: result,
          hasPaymentMethod: methods.isNotEmpty,
          paymentMethods: methods,
          selectedPaymentMethodId: defaultId,
        );
      } else {
        state = state.copyWith(isLoading: false, lastDonation: result);
      }
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  // ── Recurring donations ────────────────────────────────────────────────────

  Future<void> fetchRecurring() async {
    try {
      final list = await ApiService.fetchRecurringDonations();
      state = state.copyWith(recurringDonations: list);
    } catch (_) {}
  }

  Future<void> fetchRecentDonations() async {
    try {
      final donations = await ApiService.fetchDonations();
      state = state.copyWith(recentDonations: donations);
    } catch (_) {}
  }

  Future<bool> createRecurring({
    required int amountCents,
    required String interval,
    int? weeklyDay,
    String? monthlyTiming,
    required String masjidName,
    required String fundName,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final pmId =
          state.selectedPaymentMethodId ??
          state.paymentMethods.firstOrNull?.paymentMethodId;
      if (pmId == null) {
        state = state.copyWith(
          isLoading: false,
          error: 'No payment method selected',
        );
        return false;
      }
      final created = await ApiService.createRecurringDonation(
        amount: amountCents,
        interval: interval,
        weeklyDay: weeklyDay,
        monthlyTiming: monthlyTiming,
        masjidName: masjidName,
        fundName: fundName,
        paymentMethodId: pmId,
        currency: currency,
        charityOrganizationId: charityOrganizationId,
        fundId: fundId,
      );
      state = state.copyWith(
        isLoading: false,
        recurringDonations: [...state.recurringDonations, created],
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> updateRecurring(
    String id, {
    int? amount,
    String? paymentMethodId,
  }) async {
    try {
      final updated = await ApiService.updateRecurringDonation(
        id,
        amount: amount,
        paymentMethodId: paymentMethodId,
      );
      state = state.copyWith(
        recurringDonations: state.recurringDonations
            .map((r) => r.id == id ? updated : r)
            .toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  Future<bool> cancelRecurring(String id) async {
    try {
      await ApiService.cancelRecurringDonation(id);
      state = state.copyWith(
        recurringDonations: state.recurringDonations
            .where((r) => r.id != id)
            .toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }
}

final donationProvider = NotifierProvider<DonationNotifier, DonationState>(
  () => DonationNotifier(),
);
