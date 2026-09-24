import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../pressable_scale.dart';

/// The Wallet/Accounts "+" FAB's choice — connect a bank via Plaid, or
/// declare a manual asset (gold, property, a vehicle, etc.).
enum AddToWalletChoice { connectBank, addAsset }

/// `showAddToWalletSheet(context)` — a small chooser opened by the "+" FAB on
/// both the Wallet screen's Wallet tab and the standalone `/accounts` screen. Same
/// sheet chrome as [showTagEditorSheet]/[showConfirmationSheet]: root
/// navigator, `nc.surface`, 24pt top radius, 40×4 handle, `SafeArea(top: false)`.
Future<AddToWalletChoice?> showAddToWalletSheet(BuildContext context) {
  return showModalBottomSheet<AddToWalletChoice>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: sheetCtx.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Add to Wallet',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: sheetCtx.nc.textPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ChoiceRow(
            icon: Icons.add_link_rounded,
            label: 'Connect a bank',
            subtitle: 'Link a checking, savings, or credit card account',
            onTap: () => Navigator.pop(sheetCtx, AddToWalletChoice.connectBank),
          ),
          _ChoiceRow(
            icon: Icons.inventory_2_rounded,
            label: 'Add an asset',
            subtitle: 'Gold, property, a vehicle, or anything else you own',
            onTap: () => Navigator.pop(sheetCtx, AddToWalletChoice.addAsset),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class _ChoiceRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  const _ChoiceRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: NafiaColors.brand.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 20, color: NafiaColors.brand),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.nc.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: context.nc.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
