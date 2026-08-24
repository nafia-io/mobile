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
    state = state.copyWith(isLoading: true, error: null, searchQuery: query, zakatOnly: filterToZakat);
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

  Future<void> requestLocation() async {
    final result = await LocationService.ensurePermission();
    state = state.copyWith(locationStatus: result);
    if (result != LocationPermissionResult.granted) return;

    final position = await LocationService.getCurrentPosition();
    if (position == null) return;
    state = state.copyWith(userLat: position.latitude, userLng: position.longitude);
    await fetch();
  }
}

final charityOrganizationsProvider =
    NotifierProvider<CharityOrganizationsNotifier, CharityOrganizationsState>(
      () => CharityOrganizationsNotifier(),
    );
