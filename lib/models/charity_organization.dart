import 'package:flutter/material.dart';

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
    'zakat': Icons.auto_graph_rounded,
    'masjid': Icons.mosque_rounded,
    'community': Icons.people_rounded,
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
  });

  factory CharityOrganization.fromJson(Map<String, dynamic> json) => CharityOrganization(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        type: CharityOrganizationType.fromJson(json['type'] as String),
        logoUrl: json['logoUrl'] as String?,
        bannerUrl: json['bannerUrl'] as String?,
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
        funds: (json['funds'] as List<dynamic>? ?? [])
            .map((e) => CharityFund.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  /// e.g. "Plainfield, IN 46168"
  String get locationLabel {
    final parts = [city, ?state].join(', ');
    return '$parts $postalCode';
  }

  /// e.g. "1.2 km" or null when distance hasn't been computed.
  String? get distanceLabel =>
      distanceKm != null ? '${distanceKm!.toStringAsFixed(1)} km' : null;
}
