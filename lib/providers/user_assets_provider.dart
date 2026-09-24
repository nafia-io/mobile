import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_asset.dart';
import '../services/api_service.dart';

/// Active (non-disposed) assets by default — mirrors [AmanahState]'s shape.
/// Disposed ("sold") assets are fetched separately by the Sold section, which
/// passes `includeDisposed: true` and filters client-side, so the common case
/// (every screen but the Assets section itself) stays a small payload.
class UserAssetsState {
  final List<UserAsset> assets;
  final bool isLoading;
  final String? error;

  const UserAssetsState({
    required this.assets,
    required this.isLoading,
    this.error,
  });

  UserAssetsState copyWith({
    List<UserAsset>? assets,
    bool? isLoading,
    String? error,
  }) => UserAssetsState(
    assets: assets ?? this.assets,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );

  List<UserAsset> get active => assets.where((a) => !a.isDisposed).toList();
  List<UserAsset> get sold => assets.where((a) => a.isDisposed).toList();
}

class UserAssetsNotifier extends Notifier<UserAssetsState> {
  @override
  UserAssetsState build() {
    Future.microtask(fetch);
    return const UserAssetsState(assets: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final assets = await ApiService.fetchUserAssets(includeDisposed: true);
      state = state.copyWith(assets: assets, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<UserAsset?> create({
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
    String? currency,
  }) async {
    try {
      final asset = await ApiService.createUserAsset(
        assetType: assetType,
        label: label,
        value: value,
        purchaseDate: purchaseDate,
        currency: currency,
      );
      // Prepended, not appended — the backend always returns assets newest
      // first (`listActive`/`listAll` sort by `createdAt` descending), so
      // this keeps the optimistic list in the exact order a refetch would
      // return it in. Appending here used to mean a newly added asset's
      // insert animation played at the bottom of the list, only for it to
      // silently jump to the top the moment anything (e.g. the post-save
      // refresh sweep) caused a rebuild from fresher state.
      state = state.copyWith(assets: [asset, ...state.assets]);
      return asset;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  Future<bool> update(
    String id, {
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
  }) async {
    try {
      final updated = await ApiService.updateUserAsset(
        id,
        assetType: assetType,
        label: label,
        value: value,
        purchaseDate: purchaseDate,
      );
      state = state.copyWith(
        assets: state.assets.map((a) => a.id == id ? updated : a).toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  /// Mark as sold — see [UserAsset.isDisposed]. Re-fetches on failure rather
  /// than trying to reconcile an optimistic disposedOn against the server's
  /// own default-to-today resolution.
  Future<bool> dispose(
    String id, {
    DateTime? disposedOn,
    double? soldValue,
    String? soldCurrency,
  }) async {
    try {
      final updated = await ApiService.disposeUserAsset(
        id,
        disposedOn: disposedOn,
        soldValue: soldValue,
        soldCurrency: soldCurrency,
      );
      state = state.copyWith(
        assets: state.assets.map((a) => a.id == id ? updated : a).toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      await fetch();
      return false;
    }
  }

  Future<bool> delete(String id) async {
    final previous = state.assets;
    state = state.copyWith(
      assets: state.assets.where((a) => a.id != id).toList(),
    );
    try {
      await ApiService.deleteUserAsset(id);
      return true;
    } catch (e) {
      state = state.copyWith(assets: previous, error: e.toString());
      return false;
    }
  }
}

final userAssetsProvider =
    NotifierProvider<UserAssetsNotifier, UserAssetsState>(
      () => UserAssetsNotifier(),
    );
