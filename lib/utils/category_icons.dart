import 'package:flutter/material.dart';

/// The shipped built-in categories' icons: the server sends a slug, this maps it
/// to a real glyph. A custom category has no icon of its own (a transaction row
/// shows its *subcategory's* icon), so it — and an unrecognized slug, e.g. one
/// added by a newer app version — falls back to [kDefaultCategoryIcon] rather
/// than rendering blank.
const kDefaultCategoryIcon = Icons.category_rounded;

const Map<String, IconData> kCategoryIcons = {
  // Shipped default-taxonomy icons
  'payments': Icons.payments_rounded,
  'swap_horiz': Icons.swap_horiz_rounded,
  'credit_card': Icons.credit_card_rounded,
  'receipt_long': Icons.receipt_long_rounded,
  'percent': Icons.percent_rounded,
  'movie': Icons.movie_rounded,
  'shopping_basket': Icons.shopping_basket_rounded,
  'icecream': Icons.icecream_rounded,
  'local_cafe': Icons.local_cafe_rounded,
  'restaurant': Icons.restaurant_rounded,
  'shopping_bag': Icons.shopping_bag_rounded,
  'home_repair_service': Icons.home_repair_service_rounded,
  'medical_services': Icons.medical_services_rounded,
  'spa': Icons.spa_rounded,
  'pets': Icons.pets_rounded,
  'shield': Icons.shield_rounded,
  'build': Icons.build_rounded,
  'account_balance': Icons.account_balance_rounded,
  'volunteer_activism': Icons.volunteer_activism_rounded,
  'receipt': Icons.receipt_rounded,
  'directions_car': Icons.directions_car_rounded,
  'flight': Icons.flight_rounded,
  'school': Icons.school_rounded,
  'house': Icons.house_rounded,
  'bolt': Icons.bolt_rounded,
  'category': Icons.category_rounded,
};

IconData iconForSlug(String? slug) =>
    kCategoryIcons[slug] ?? kDefaultCategoryIcon;
