import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/tax_receipt.dart';
import '../services/api_service.dart';

/// Everything the donor-details flow reaches outside the app, in one place so tests can stand in
/// for it (the same shape as `CharitySearchApi`).
class DonorProfileApi {
  const DonorProfileApi();

  Future<DonorProfileResponse> fetch() => ReceiptsApi.fetchDonorProfile();

  Future<DonorProfile> save({
    required String firstName,
    String? middleInitial,
    required String lastName,
    required PostalAddress address,
    bool confirmNoUnit = false,
    bool confirmAsEntered = false,
  }) => ReceiptsApi.saveDonorProfile(
    firstName: firstName,
    middleInitial: middleInitial,
    lastName: lastName,
    address: address,
    confirmNoUnit: confirmNoUnit,
    confirmAsEntered: confirmAsEntered,
  );

  Future<List<AddressSuggestion>> suggest({required String query, required String session, String? country}) =>
      ReceiptsApi.suggestAddresses(query: query, session: session, country: country);

  Future<PostalAddress> details({required String id, required String session}) =>
      ReceiptsApi.addressDetails(id: id, session: session);

  Future<AddressCheck> validate(PostalAddress address) => ReceiptsApi.validateAddress(address);
}

final donorProfileApiProvider = Provider<DonorProfileApi>((_) => const DonorProfileApi());

class DonorProfileState {
  final bool loaded;
  final bool isLoading;
  final String? error;
  final DonorProfile? profile;
  final String? suggestedFirstName;
  final String? suggestedLastName;

  /// False when addresses are typed in (no lookup on the server): the form opens directly.
  final bool addressSearch;

  const DonorProfileState({
    this.loaded = false,
    this.isLoading = false,
    this.error,
    this.profile,
    this.suggestedFirstName,
    this.suggestedLastName,
    this.addressSearch = true,
  });

  /// Giving needs this; without it the server answers 428.
  bool get complete => profile != null;

  DonorProfileState copyWith({
    bool? loaded,
    bool? isLoading,
    Object? error = _keep,
    Object? profile = _keep,
    String? suggestedFirstName,
    String? suggestedLastName,
  }) => DonorProfileState(
    loaded: loaded ?? this.loaded,
    isLoading: isLoading ?? this.isLoading,
    error: identical(error, _keep) ? this.error : error as String?,
    profile: identical(profile, _keep) ? this.profile : profile as DonorProfile?,
    suggestedFirstName: suggestedFirstName ?? this.suggestedFirstName,
    suggestedLastName: suggestedLastName ?? this.suggestedLastName,
    addressSearch: addressSearch,
  );

  static const Object _keep = Object();
}

/// The donor's legal name and mailing address, as a receipt will print them.
///
/// Demand-driven like `goalsProvider`: nothing fetches until a screen that needs it asks, because
/// most sessions never give or set up round-ups and a request per cold start would be pure cost.
class DonorProfileNotifier extends Notifier<DonorProfileState> {
  Future<void>? _inFlight;

  @override
  DonorProfileState build() => const DonorProfileState();

  /// Loads once per session; [force] reloads (after a save elsewhere, say).
  Future<void> ensureLoaded({bool force = false}) {
    if (state.loaded && !force) return Future.value();
    return _inFlight ??= _load().whenComplete(() => _inFlight = null);
  }

  Future<void> _load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final r = await ref.read(donorProfileApiProvider).fetch();
      state = DonorProfileState(
        loaded: true,
        profile: r.profile,
        suggestedFirstName: r.suggestedFirstName,
        suggestedLastName: r.suggestedLastName,
        addressSearch: r.addressSearch,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Saves the details. Throws what the server said, so the form can show it.
  Future<DonorProfile> save({
    required String firstName,
    String? middleInitial,
    required String lastName,
    required PostalAddress address,
    bool confirmNoUnit = false,
    bool confirmAsEntered = false,
  }) async {
    final saved = await ref
        .read(donorProfileApiProvider)
        .save(
          firstName: firstName,
          middleInitial: middleInitial,
          lastName: lastName,
          address: address,
          confirmNoUnit: confirmNoUnit,
          confirmAsEntered: confirmAsEntered,
        );
    state = state.copyWith(loaded: true, isLoading: false, error: null, profile: saved);
    return saved;
  }

  /// A new account on the same device must never inherit the previous one's name and address.
  void reset() => state = const DonorProfileState();
}

final donorProfileProvider = NotifierProvider<DonorProfileNotifier, DonorProfileState>(DonorProfileNotifier.new);

/// Before money moves: make sure the donor has given the legal name and address a tax receipt
/// carries, asking for them (full-screen) if not. Resolves true when giving may go on.
///
/// A failed lookup lets the flow continue rather than trap the donor: the server enforces the
/// requirement itself (428) and the flow answers that by asking again.
Future<bool> ensureDonorDetails(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(donorProfileProvider.notifier);
  await notifier.ensureLoaded();
  final state = ref.read(donorProfileProvider);
  if (state.complete) return true;
  if (state.error != null) return true;
  if (!context.mounted) return false;
  final saved = await context.push<bool>('/donor-details');
  return saved == true;
}
