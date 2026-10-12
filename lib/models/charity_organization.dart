import '../utils/asset_url.dart';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'tax_receipt.dart';

enum CharityOrganizationType {
  masjid,
  charityOrg;

  static CharityOrganizationType fromJson(String value) => switch (value) {
    'MASJID' => CharityOrganizationType.masjid,
    'CHARITY_ORG' => CharityOrganizationType.charityOrg,
    _ => CharityOrganizationType.charityOrg,
  };
}

class CharityFund {
  final int id;
  final String label;
  final String description;
  final String iconKey;
  final bool isZakat;
  final String currency;
  final bool chargesEnabled;

  const CharityFund({
    required this.id,
    required this.label,
    required this.description,
    required this.iconKey,
    this.isZakat = false,
    this.currency = 'usd',
    this.chargesEnabled = false,
  });

  factory CharityFund.fromJson(Map<String, dynamic> json) => CharityFund(
    id: (json['id'] as num).toInt(),
    label: json['label'] as String,
    description: json['description'] as String,
    iconKey: json['iconKey'] as String,
    isZakat: json['isZakat'] as bool? ?? false,
    currency: json['currency'] as String? ?? 'usd',
    chargesEnabled: json['chargesEnabled'] as bool? ?? false,
  );

  static const _icons = {
    'zakat': Icons.balance_rounded,
    'masjid': Icons.mosque_rounded,
    'community': Icons.groups_rounded,
    'education': Icons.menu_book_rounded,
    'food': Icons.soup_kitchen_rounded,
    'general': Icons.volunteer_activism_rounded,
  };

  IconData get icon => _icons[iconKey] ?? Icons.volunteer_activism_rounded;
}

class CharityOrganization {
  final int id;
  final String name;
  final CharityOrganizationType type;
  final String? logoUrl;
  final String? bannerUrl;
  final String? description;
  final String addressLine1;
  final String? addressLine2;
  final String city;
  final String? state;
  final String postalCode;
  final String country;
  final double latitude;
  final double longitude;
  final double? distanceKm;
  final List<CharityFund> funds;

  /// Whether a gift to this charity earns a tax receipt, and under which country's rules. Null from
  /// a server that predates tax receipts, which the UI reads as "nothing to say".
  final TaxReceiptInfo? taxReceipts;

  const CharityOrganization({
    required this.id,
    required this.name,
    required this.type,
    this.logoUrl,
    this.bannerUrl,
    this.description,
    required this.addressLine1,
    this.addressLine2,
    required this.city,
    this.state,
    required this.postalCode,
    required this.country,
    required this.latitude,
    required this.longitude,
    this.distanceKm,
    this.funds = const [],
    this.taxReceipts,
  });

  factory CharityOrganization.fromJson(Map<String, dynamic> json) => CharityOrganization(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String,
    type: CharityOrganizationType.fromJson(json['type'] as String),
    logoUrl: resolveAssetUrl(json['logoUrl'] as String?),
    bannerUrl: resolveAssetUrl(json['bannerUrl'] as String?),
    description: json['description'] as String?,
    addressLine1: json['addressLine1'] as String,
    addressLine2: json['addressLine2'] as String?,
    city: json['city'] as String,
    state: json['state'] as String?,
    postalCode: json['postalCode'] as String,
    country: json['country'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
    funds: (json['funds'] as List<dynamic>? ?? []).map((e) => CharityFund.fromJson(e as Map<String, dynamic>)).toList(),
    taxReceipts: json['taxReceipts'] == null
        ? null
        : TaxReceiptInfo.fromJson(json['taxReceipts'] as Map<String, dynamic>),
  );

  /// e.g. "Plainfield, IN 46168"
  String get locationLabel {
    final parts = [city, ?state].join(', ');
    return '$parts $postalCode';
  }

  /// e.g. "Scarborough, ON": a list row has no room for the postal code.
  String get placeLabel => [city, ?state].join(', ');

  /// Up to two letters for a logo-less masjid, from the words that name it rather than the
  /// ones every masjid shares ("Masjid An-Noor" → "AN", "Toronto East Islamic Centre" → "TE").
  String get initials => initialsOf(name);

  static String initialsOf(String name) {
    const generic = {'masjid', 'mosque', 'islamic', 'centre', 'center', 'of', 'the', 'and', 'muslim', 'society'};
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final parts = [
      for (final w in words)
        if (!generic.contains(w.toLowerCase())) ...w.split('-').where((p) => p.isNotEmpty),
    ];
    final source = parts.isNotEmpty ? parts : words;
    if (source.isEmpty) return '?';
    if (source.length == 1) {
      final w = source.first;
      return w.substring(0, w.length < 2 ? w.length : 2).toUpperCase();
    }
    return (source[0][0] + source[1][0]).toUpperCase();
  }

  /// e.g. "1.2 km" or "0.7 mi", in the units of the phone's region, or null when no distance
  /// was computed (no location). One list never mixes the two.
  String? get distanceLabel => distanceLabelIn(miles: regionUsesMiles());

  String? distanceLabelIn({required bool miles}) {
    final km = distanceKm;
    if (km == null) return null;
    final value = miles ? km * 0.621371 : km;
    final unit = miles ? 'mi' : 'km';
    return value < 10 ? '${value.toStringAsFixed(1)} $unit' : '${value.round()} $unit';
  }

  /// The US (and the two other countries that never went metric) measure road distance in miles.
  static bool regionUsesMiles([String? countryCode]) {
    final code = countryCode ?? PlatformDispatcher.instance.locale.countryCode;
    return const {'US', 'LR', 'MM'}.contains(code?.toUpperCase());
  }
}
