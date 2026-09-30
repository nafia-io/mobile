import 'package:flutter/material.dart';

/// Icon slugs are what the server stores and validates (a simple
/// `^[a-z0-9_]{1,32}$` format check — it doesn't know what a "valid" icon
/// is, only what's safe to store). This allowlist is the client's own
/// mapping from slug to a real glyph; an unrecognized slug (e.g. one added
/// by a newer app version) falls back to [kDefaultCategoryIcon] rather than
/// crashing or rendering blank.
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
  // Extra choices for custom categories
  'fastfood': Icons.fastfood_rounded,
  'local_drink': Icons.local_drink_rounded,
  'fitness_center': Icons.fitness_center_rounded,
  'sports_esports': Icons.sports_esports_rounded,
  'child_care': Icons.child_care_rounded,
  'work': Icons.work_rounded,
  'savings': Icons.savings_rounded,
  'card_giftcard': Icons.card_giftcard_rounded,
  'local_hospital': Icons.local_hospital_rounded,
  'local_grocery_store': Icons.local_grocery_store_rounded,
  'checkroom': Icons.checkroom_rounded,
  'devices': Icons.devices_rounded,
  'pool': Icons.pool_rounded,
  'brush': Icons.brush_rounded,
  'mosque': Icons.mosque_rounded,
  'star': Icons.star_rounded,
};

IconData iconForSlug(String? slug) =>
    kCategoryIcons[slug] ?? kDefaultCategoryIcon;
