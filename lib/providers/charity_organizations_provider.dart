import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/charity_organization.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';

class CharityOrganizationsState {
  final List<CharityOrganization> orgs;
  final bool isLoading;
  final String? error;
  final String searchQuery;
  final bool zakatOnly;
  final LocationPermissionResult? locationStatus;
  final double? userLat;
  final double? userLng;

  const CharityOrganizationsState({
    this.orgs = const [],
    this.isLoading = false,
    this.error,
    this.searchQuery = '',
    this.zakatOnly = false,
    this.locationStatus,
    this.userLat,
    this.userLng,
  });

  bool get hasLocation => userLat != null && userLng != null;

  CharityOrganizationsState copyWith({
    List<CharityOrganization>? orgs,
    bool? isLoading,
    String? error,
    String? searchQuery,
    bool? zakatOnly,
    LocationPermissionResult? locationStatus,
    double? userLat,
    double? userLng,
  }) => CharityOrganizationsState(
    orgs: orgs ?? this.orgs,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    searchQuery: searchQuery ?? this.searchQuery,
    zakatOnly: zakatOnly ?? this.zakatOnly,
    locationStatus: locationStatus ?? this.locationStatus,
    userLat: userLat ?? this.userLat,
    userLng: userLng ?? this.userLng,
  );
}

class CharityOrganizationsNotifier extends Notifier<CharityOrganizationsState> {
  @override
  CharityOrganizationsState build() => const CharityOrganizationsState();

  /// [zakatOnly], when passed, replaces the current filter (e.g. from a
  /// toggle in the masjid picker) — omit it to refetch with whatever filter
  /// is already active, same pattern [search] already follows.
  Future<void> fetch({String? search, bool? zakatOnly}) async {
    final query = search ?? state.searchQuery;
    final filterToZakat = zakatOnly ?? state.zakatOnly;
    state = state.copyWith(
      isLoading: true,
      error: null,
      searchQuery: query,
      zakatOnly: filterToZakat,
    );
    try {
      final orgs = await ApiService.fetchCharityOrganizations(
        search: query,
        lat: state.userLat,
        lng: state.userLng,
        zakatOnly: filterToZakat,
      );
      state = state.copyWith(isLoading: false, orgs: orgs);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// First load of the masjid picker. Resolves location *before* fetching so the very
  /// first list is already sorted by proximity with distances attached, rather than
  /// loading an unsorted list and swapping it out a moment later.
  ///
  /// This is also the only thing that populates [CharityOrganizationsState.locationStatus],
  /// which is what makes the "enable location" banner appear at all — without it a denied
  /// user gets a silently distance-less list and no way to fix it.
  Future<void> initialize() async {
    await _resolveLocation();
    await fetch();
  }

  /// The banner's explicit retry after a denial. Refetches only when a position was
  /// actually obtained, since otherwise the list would be identical.
  Future<void> requestLocation() async {
    if (await _resolveLocation()) await fetch();
  }

  /// Records the permission result either way — a denial has to reach the UI — and
  /// returns whether a usable position came back.
  Future<bool> _resolveLocation() async {
    final result = await LocationService.ensurePermission();
    state = state.copyWith(locationStatus: result);
    if (result != LocationPermissionResult.granted) return false;

    final position = await LocationService.getCurrentPosition();
    if (position == null) return false;
    state = state.copyWith(
      userLat: position.latitude,
      userLng: position.longitude,
    );
    return true;
  }
}

final charityOrganizationsProvider =
    NotifierProvider<CharityOrganizationsNotifier, CharityOrganizationsState>(
      () => CharityOrganizationsNotifier(),
    );

/// The single-org profile fetch (banner photo + description) backing the
/// Fund step's masjid header — kept separate from [charityOrganizationsProvider]
/// so the list picker never pays for a cover photo per row; this is only
/// requested once a donor has actually selected an org. `.family` keyed by
/// org id, so switching masjids re-triggers a fresh loading state rather
/// than reusing a stale one.
final charityOrganizationProfileProvider =
    FutureProvider.family<CharityOrganization, int>(
      (ref, orgId) => ApiService.fetchCharityOrganization(orgId),
    );
