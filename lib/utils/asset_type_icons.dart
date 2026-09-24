import 'package:flutter/material.dart';

/// Icon slugs are what the server stores for each asset type (see
/// `AssetTypeDefinition` / `GET /assets/types`) — the same convention as
/// [kCategoryIcons]: a simple slug the server validates the shape of but
/// doesn't interpret. This allowlist is the client's own mapping from slug to
/// a real glyph; an unrecognized/missing slug (the catalog hasn't loaded yet,
/// the fetch failed, or a newer server sent one this build doesn't know)
/// falls back to [kDefaultAssetTypeIcon] rather than crashing or blank.
const kDefaultAssetTypeIcon = Icons.category_rounded;
const kDefaultAssetTypeColor = Color(0xFF78716C); // neutral

const Map<String, IconData> kAssetTypeIcons = {
  'workspace_premium': Icons.workspace_premium_rounded,
  'home_work': Icons.home_work_rounded,
  'directions_car': Icons.directions_car_rounded,
  'payments': Icons.payments_rounded,
  'trending_up': Icons.trending_up_rounded,
  'storefront': Icons.storefront_rounded,
  'currency_bitcoin': Icons.currency_bitcoin_rounded,
  'inventory_2': Icons.inventory_2_rounded,
  // The server's own synthesized default for a type it has no seeded
  // definition for yet.
  'category': Icons.category_rounded,
};

IconData assetTypeIconForSlug(String? slug) =>
    kAssetTypeIcons[slug] ?? kDefaultAssetTypeIcon;
