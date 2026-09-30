import 'package:flutter/material.dart';

import '../utils/asset_type_icons.dart';
import '../utils/category_color.dart';

/// A user-declared (non-Plaid) asset — gold, property, a vehicle, etc. Mirrors
/// the backend's `io.nafia.domain.AssetType`. Purely a display/organizational
/// dimension for now; [UserAsset.assetType] never changes what it counts as in
/// net worth (always `MANUAL_ASSET` there) — see the backend's own doc comment
/// on `AccountClass.MANUAL_ASSET`.
enum AssetType {
  gold,
  silver,
  property,
  vehicle,
  cashOnHand,
  investment,
  business,
  crypto,
  other;

  /// Any wire value this build doesn't recognize falls back to [other] rather
  /// than throwing — a newer server's type must not crash the Assets section.
  static AssetType fromWire(String? raw) {
    switch (raw) {
      case 'GOLD':
        return AssetType.gold;
      case 'SILVER':
        return AssetType.silver;
      case 'PROPERTY':
        return AssetType.property;
      case 'VEHICLE':
        return AssetType.vehicle;
      case 'CASH_ON_HAND':
        return AssetType.cashOnHand;
      case 'INVESTMENT':
        return AssetType.investment;
      case 'BUSINESS':
        return AssetType.business;
      case 'CRYPTO':
        return AssetType.crypto;
      default:
        return AssetType.other;
    }
  }

  String get wire => switch (this) {
    AssetType.gold => 'GOLD',
    AssetType.silver => 'SILVER',
    AssetType.property => 'PROPERTY',
    AssetType.vehicle => 'VEHICLE',
    AssetType.cashOnHand => 'CASH_ON_HAND',
    AssetType.investment => 'INVESTMENT',
    AssetType.business => 'BUSINESS',
    AssetType.crypto => 'CRYPTO',
    AssetType.other => 'OTHER',
  };

  String get label => switch (this) {
    AssetType.gold => 'Gold',
    AssetType.silver => 'Silver',
    AssetType.property => 'Property',
    AssetType.vehicle => 'Vehicle',
    AssetType.cashOnHand => 'Cash on hand',
    AssetType.investment => 'Investment',
    AssetType.business => 'Business',
    AssetType.crypto => 'Crypto',
    AssetType.other => 'Other',
  };
}

/// `GET /api/assets`'s row shape — see the backend's `UserAssetDto`.
class UserAsset {
  final String id;
  final AssetType assetType;
  final String? label;
  final double value;
  final DateTime? purchaseDate;
  final DateTime? disposedOn;
  final int createdAt;
  final int updatedAt;

  /// Native currency of [value], plus its reporting-currency equivalent — same
  /// per-row native/converted-total convention as [AmanahRecord].
  final String currency;
  final String reportingCurrency;
  final double? reportingValue;

  /// Whether *this* row's type supports "Mark as sold" — mirrors the backend's
  /// per-`AssetType` rule (e.g. cash on hand can't be "sold"). Defaults to
  /// true so an older/odd payload missing the field still shows the action
  /// rather than silently losing it.
  final bool sellable;

  /// What it actually sold for, and in what currency — set together with
  /// [disposedOn]. Purely informational; [value]/[currency] is still what
  /// counted toward net worth up to that date.
  final double? soldValue;
  final String? soldCurrency;

  bool get isDisposed => disposedOn != null;

  /// True when this row can't contribute to a converted total.
  bool get incomplete => reportingValue == null;

  /// A label if the user gave one, otherwise the type's own display name.
  String get displayName =>
      (label != null && label!.trim().isNotEmpty) ? label! : assetType.label;

  const UserAsset({
    required this.id,
    required this.assetType,
    this.label,
    required this.value,
    this.purchaseDate,
    this.disposedOn,
    required this.createdAt,
    required this.updatedAt,
    this.currency = 'USD',
    this.reportingCurrency = 'USD',
    this.reportingValue,
    this.sellable = true,
    this.soldValue,
    this.soldCurrency,
  });

  UserAsset copyWith({
    String? id,
    AssetType? assetType,
    String? label,
    double? value,
    DateTime? purchaseDate,
    DateTime? disposedOn,
    int? createdAt,
    int? updatedAt,
    String? currency,
    String? reportingCurrency,
    double? reportingValue,
    bool? sellable,
    double? soldValue,
    String? soldCurrency,
  }) => UserAsset(
    id: id ?? this.id,
    assetType: assetType ?? this.assetType,
    label: label ?? this.label,
    value: value ?? this.value,
    purchaseDate: purchaseDate ?? this.purchaseDate,
    disposedOn: disposedOn ?? this.disposedOn,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    currency: currency ?? this.currency,
    reportingCurrency: reportingCurrency ?? this.reportingCurrency,
    reportingValue: reportingValue ?? this.reportingValue,
    sellable: sellable ?? this.sellable,
    soldValue: soldValue ?? this.soldValue,
    soldCurrency: soldCurrency ?? this.soldCurrency,
  );

  factory UserAsset.fromJson(Map<String, dynamic> json) => UserAsset(
    id: json['id'] as String,
    assetType: AssetType.fromWire(json['assetType'] as String?),
    label: json['label'] as String?,
    value: (json['value'] as num).toDouble(),
    purchaseDate: (json['purchaseDate'] as String?) == null
        ? null
        : DateTime.tryParse(json['purchaseDate'] as String),
    disposedOn: (json['disposedOn'] as String?) == null
        ? null
        : DateTime.tryParse(json['disposedOn'] as String),
    createdAt: json['createdAt'] as int,
    updatedAt: json['updatedAt'] as int,
    currency: json['currency'] as String? ?? 'USD',
    reportingCurrency:
        json['reportingCurrency'] as String? ??
        json['currency'] as String? ??
        'USD',
    reportingValue: json.containsKey('reportingValue')
        ? (json['reportingValue'] as num?)?.toDouble()
        : (json['value'] as num).toDouble(),
    sellable: json['sellable'] as bool? ?? true,
    soldValue: (json['soldValue'] as num?)?.toDouble(),
    soldCurrency: json['soldCurrency'] as String?,
  );
}

/// One entry of the asset-type catalog served by `GET /api/assets/types` —
/// see the backend's `AssetTypeDto`. Fetched only when the user opens "Add an
/// asset", never eagerly — see `assetTypesProvider`.
class AssetTypeOption {
  final AssetType type;
  final bool sellable;

  /// Icon slug / `#RRGGBB` colour / long and short display names, as seeded
  /// server-side (`AssetTypeDefinition`). Null/blank when an older server
  /// omits them, in which case [resolvedIcon]/[resolvedColor]/[longName]/
  /// [shortName] fall back to [type]'s own baked-in defaults.
  final String? icon;
  final String? color;
  final String longName;
  final String shortName;

  const AssetTypeOption({
    required this.type,
    required this.sellable,
    this.icon,
    this.color,
    required this.longName,
    required this.shortName,
  });

  factory AssetTypeOption.fromJson(Map<String, dynamic> json) {
    final type = AssetType.fromWire(json['assetType'] as String?);
    return AssetTypeOption(
      type: type,
      sellable: json['sellable'] as bool? ?? true,
      icon: json['icon'] as String?,
      color: json['color'] as String?,
      longName: (json['longName'] as String?) ?? type.label,
      shortName: (json['shortName'] as String?) ?? type.label,
    );
  }

  IconData get resolvedIcon => assetTypeIconForSlug(icon);
  Color get resolvedColor => parseCategoryColor(color, kDefaultAssetTypeColor);
}

/// The icon/colour/long-and-short-name to actually render for [type] — the
/// matching entry from the server-fetched [catalog], or a generic default
/// (the catalog hasn't loaded yet, the fetch failed, or a newer server sent a
/// type this build doesn't know) rather than [type]'s own duplicate copy of
/// what the backend already defines. Centralizes the same catalog lookup
/// every asset-rendering widget needs, so a loading/failed/stale [catalog]
/// never leaves a blank or crashing row.
class AssetTypeVisual {
  final IconData icon;
  final Color color;
  final String longName;
  final String shortName;

  const AssetTypeVisual({
    required this.icon,
    required this.color,
    required this.longName,
    required this.shortName,
  });

  factory AssetTypeVisual.resolve(
    AssetType type,
    List<AssetTypeOption>? catalog,
  ) {
    AssetTypeOption? match;
    if (catalog != null) {
      for (final option in catalog) {
        if (option.type == type) {
          match = option;
          break;
        }
      }
    }
    if (match == null) {
      return AssetTypeVisual(
        icon: kDefaultAssetTypeIcon,
        color: kDefaultAssetTypeColor,
        longName: type.label,
        shortName: type.label,
      );
    }
    return AssetTypeVisual(
      icon: match.resolvedIcon,
      color: match.resolvedColor,
      longName: match.longName,
      shortName: match.shortName,
    );
  }
}
