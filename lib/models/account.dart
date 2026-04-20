import 'package:flutter/material.dart';

class Account {
  final String id;
  final String itemId;
  final String institution;
  final String name;
  final String mask;
  final double balance;
  final String currency;
  final String type;
  final Color color;

  const Account({
    required this.id,
    required this.itemId,
    required this.institution,
    required this.name,
    required this.mask,
    required this.balance,
    required this.currency,
    required this.type,
    required this.color,
  });

  Account copyWith({
    String? id,
    String? itemId,
    String? institution,
    String? name,
    String? mask,
    double? balance,
    String? currency,
    String? type,
    Color? color,
  }) {
    return Account(
      id: id ?? this.id,
      itemId: itemId ?? this.itemId,
      institution: institution ?? this.institution,
      name: name ?? this.name,
      mask: mask ?? this.mask,
      balance: balance ?? this.balance,
      currency: currency ?? this.currency,
      type: type ?? this.type,
      color: color ?? this.color,
    );
  }
}
