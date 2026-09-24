import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_asset.dart';
import '../services/api_service.dart';

/// The asset-type catalog (`GET /api/assets/types`) — icon slug, colour and
/// long/short display name per type (see `AssetTypeVisual.resolve`), plus
/// which types are sellable. A plain [FutureProvider], not primed at app
/// start: Riverpod only runs its `build` the first time something
/// `watch`/`read`s it, which in practice is whenever the Wallet tab (or the
/// type picker/editor/mark-sold sheets) first needs to render an asset's
/// icon/colour/name — not eagerly on launch. The backend caches its own
/// response for a day, so repeat app opens rarely cost a real DB read either.
final assetTypesProvider = FutureProvider<List<AssetTypeOption>>((ref) {
  return ApiService.fetchAssetTypes();
});
