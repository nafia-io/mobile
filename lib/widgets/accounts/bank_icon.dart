import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/bank_connection.dart';
import '../../utils/category_color.dart';

/// A connection's real Plaid logo, falling back to an accent-tinted initial
/// when Plaid has none on file or the server hasn't resolved one yet. Shared
/// by the Wallet accounts list ([BankConnection]-grouped rows) and the "add
/// an account to an existing bank" institution picker, so both show
/// identical bank branding — the same recognizable-at-a-glance logo/color
/// Plaid's own duplicate-items guidance recommends for a bank list.
class BankIcon extends StatelessWidget {
  static const double defaultSize = 44;

  final BankConnection connection;
  final double size;
  const BankIcon({
    super.key,
    required this.connection,
    this.size = defaultSize,
  });

  @override
  Widget build(BuildContext context) {
    final logoBytes = _decodeLogo(connection.institutionLogo);
    final accent = parseCategoryColor(
      connection.institutionPrimaryColor,
      NafiaColors.brand,
    );
    if (logoBytes != null) {
      final radius = size * 0.3;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: context.nc.border),
        ),
        // No inset padding and BoxFit.cover — Plaid's institution logos are
        // already tightly cropped, so containing them left visible white
        // margin around the mark instead of filling the tile edge to edge.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.memory(
            logoBytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        ),
      );
    }
    final initial = connection.displayName.trim().isNotEmpty
        ? connection.displayName.trim()[0].toUpperCase()
        : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w800,
          color: accent,
        ),
      ),
    );
  }

  static Uint8List? _decodeLogo(String? base64Logo) {
    if (base64Logo == null || base64Logo.isEmpty) return null;
    try {
      return base64Decode(base64Logo);
    } catch (_) {
      return null;
    }
  }
}
