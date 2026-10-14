import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/charity_organization.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';

/// How long to wait for the phone to find itself before settling for the A–Z list.
const _kPositionTimeout = Duration(seconds: 8);

/// Masjids asked for in every page after the first, as the list is scrolled.
const kCharityPageSize = 10;

/// Height of one masjid row with its gap, and of everything above the list (app bar, progress,
/// heading, search, label).
const _kRowExtent = 78.0;
const _kChromeAboveList = 340.0;

/// How many masjids to ask for first: the rows a screen of [screenHeight] shows, and three more to
/// scroll into, so a screenful costs one small request and nothing is left to wait for.
int charityFirstPageSize(double screenHeight) =>
    (((screenHeight - _kChromeAboveList) / _kRowExtent).ceil() + 3).clamp(8, 30);

class CharityOrganizationsState {
  final List<CharityOrganization> orgs;
  final bool isLoading;

  /// Whether a first answer (or failure) has come back, so "no masjids" is never shown before it.
  final bool loaded;

  /// More masjids exist past [orgs] (the last page came back full).
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;

  /// Allowed to use location and still waiting for the phone's position.
  final bool locating;
  final String? error;
  final String searchQuery;
  final LocationPermissionResult? locationStatus;
  final double? userLat;
  final double? userLng;

  const CharityOrganizationsState({
    this.orgs = const [],
    this.isLoading = false,
    this.loaded = false,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.locating = false,
    this.error,
    this.searchQuery = '',
    this.locationStatus,
    this.userLat,
    this.userLng,
  });

  bool get hasLocation => userLat != null && userLng != null;

  /// Allowed, but no position came back (yet): a card should say so rather than leave a bare A–Z.
  bool get locationNotFound => locationStatus == LocationPermissionResult.granted && !hasLocation && !locating;

  CharityOrganizationsState copyWith({
    List<CharityOrganization>? orgs,
    bool? isLoading,
    bool? loaded,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    bool? locating,
    String? error,
    String? searchQuery,
    LocationPermissionResult? locationStatus,
    double? userLat,
    double? userLng,
  }) => CharityOrganizationsState(
    orgs: orgs ?? this.orgs,
    isLoading: isLoading ?? this.isLoading,
    loaded: loaded ?? this.loaded,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    locating: locating ?? this.locating,
    error: error,
    searchQuery: searchQuery ?? this.searchQuery,
    locationStatus: locationStatus ?? this.locationStatus,
    userLat: userLat ?? this.userLat,
    userLng: userLng ?? this.userLng,
  );
}

/// Everything the masjid search reaches outside the app (location and the API), in one place so
/// tests can stand in for it.
class CharitySearchApi {
  const CharitySearchApi();

  Future<LocationPermissionResult> checkStatus() => LocationService.checkStatus();
  Future<LocationPermissionResult> requestPermission() => LocationService.ensurePermission();

  Future<({double lat, double lng})?> position() async {
    final p = await LocationService.getCurrentPosition();
    return p == null ? null : (lat: p.latitude, lng: p.longitude);
  }

  Future<List<CharityOrganization>> search({
    String? search,
    double? lat,
    double? lng,
    int limit = kCharityPageSize,
    int offset = 0,
  }) => CharitiesApi.fetchCharityOrganizations(search: search, lat: lat, lng: lng, limit: limit, offset: offset);

  Future<CharityOrganization> profile(int id) => CharitiesApi.fetchCharityOrganization(id);

  Future<void> openSettingsFor(LocationPermissionResult status) => status == LocationPermissionResult.serviceDisabled
      ? LocationService.openLocationSettings()
      : LocationService.openAppSettings();
}

final charitySearchApiProvider = Provider<CharitySearchApi>((_) => const CharitySearchApi());

class CharityOrganizationsNotifier extends Notifier<CharityOrganizationsState> {
  int _request = 0;

  /// Where the next page starts: what the server has handed over, duplicates and all.
  int _offset = 0;

  /// Size of the first page of every search; see [charityFirstPageSize].
  int _firstPageSize = kCharityPageSize;

  @override
  CharityOrganizationsState build() => const CharityOrganizationsState();

  CharitySearchApi get _api => ref.read(charitySearchApiProvider);

  /// The first page of a (new) search; replaces the list.
  Future<void> fetch({String? search}) async {
    final query = search ?? state.searchQuery;
    final request = ++_request;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      loadMoreFailed: false,
      error: null,
      searchQuery: query,
    );
    try {
      final orgs = await _api.search(search: query, lat: state.userLat, lng: state.userLng, limit: _firstPageSize);
      // A newer search was typed meanwhile; its answer is the one that counts.
      if (request != _request) return;
      _offset = orgs.length;
      state = state.copyWith(isLoading: false, loaded: true, orgs: orgs, hasMore: orgs.length >= _firstPageSize);
    } catch (e) {
      if (request != _request) return;
      state = state.copyWith(isLoading: false, loaded: true, hasMore: false, error: e.toString());
    }
  }

  /// The next page, appended. Called as the list nears its end; does nothing while a page is on
  /// its way, when there is no more, or after a failure (that waits for [retryLoadMore]).
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoading || state.isLoadingMore || state.loadMoreFailed) return;
    final request = _request;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _api.search(
        search: state.searchQuery,
        lat: state.userLat,
        lng: state.userLng,
        limit: kCharityPageSize,
        offset: _offset,
      );
      if (request != _request) return;
      _offset += page.length;
      final seen = {for (final o in state.orgs) o.id};
      state = state.copyWith(
        isLoadingMore: false,
        orgs: [...state.orgs, ...page.where((o) => !seen.contains(o.id))],
        hasMore: page.length >= kCharityPageSize,
      );
    } catch (_) {
      if (request != _request) return;
      state = state.copyWith(isLoadingMore: false, loadMoreFailed: true);
    }
  }

  Future<void> retryLoadMore() {
    state = state.copyWith(loadMoreFailed: false);
    return loadMore();
  }

  /// First load of the masjid picker. Lists A–Z at once, then, only if location is already
  /// allowed, reorders nearest first when a position arrives. A phone can take a long time to
  /// find itself (or never), and the list must not wait on it. The permission is only
  /// *checked*: asking happens when the user taps for it. [firstPageSize] is how many to ask for
  /// first (see [charityFirstPageSize]).
  Future<void> initialize({int? firstPageSize}) async {
    if (firstPageSize != null) _firstPageSize = firstPageSize;
    final first = fetch();
    await _resolveLocation(prompt: false, onPosition: first);
    await first;
  }

  /// The user asked to use their location. Refetches only when a position came back, since
  /// otherwise the list would be identical.
  Future<void> requestLocation() async {
    await _resolveLocation(prompt: true);
  }

  /// Back from Settings (or anywhere): picks up a permission granted meanwhile, without
  /// prompting.
  Future<void> recheckLocation() async {
    if (state.hasLocation) return;
    await _resolveLocation(prompt: false);
  }

  Future<void> openLocationSettings() async {
    final status = state.locationStatus;
    if (status != null) await _api.openSettingsFor(status);
  }

  /// Records the permission result either way (a denial has to reach the UI) and returns
  /// whether a usable position came back. [onPosition] is awaited before the position is
  /// stored, so a slower list answer cannot land over the nearest-first one.
  Future<bool> _resolveLocation({required bool prompt, Future<void>? onPosition}) async {
    final result = prompt ? await _api.requestPermission() : await _api.checkStatus();
    state = state.copyWith(locationStatus: result, locating: result == LocationPermissionResult.granted);
    if (result != LocationPermissionResult.granted) return false;

    ({double lat, double lng})? position;
    try {
      position = await _api.position().timeout(_kPositionTimeout);
    } on TimeoutException {
      position = null;
    }
    if (position == null) {
      state = state.copyWith(locating: false);
      return false;
    }
    state = state.copyWith(userLat: position.lat, userLng: position.lng, locating: false);
    if (onPosition != null) await onPosition;
    await fetch();
    return true;
  }
}

final charityOrganizationsProvider = NotifierProvider<CharityOrganizationsNotifier, CharityOrganizationsState>(
  () => CharityOrganizationsNotifier(),
);

/// The single-org profile fetch (banner photo + description) backing the
/// Fund step's masjid header — kept separate from [charityOrganizationsProvider]
/// so the list picker never pays for a cover photo per row; this is only
/// requested once a donor has actually selected an org. `.family` keyed by
/// org id, so switching masjids re-triggers a fresh loading state rather
/// than reusing a stale one.
final charityOrganizationProfileProvider = FutureProvider.family<CharityOrganization, int>(
  (ref, orgId) => ref.read(charitySearchApiProvider).profile(orgId),
);
