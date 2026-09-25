import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../action_sheet_menu.dart';

/// The Wallet/Accounts "+" FAB's choice — connect a bank (which itself may
/// resolve to either a brand-new Plaid Link or, if the user has existing
/// connections, a chooser that lets them add an account to one of those via
/// Update Mode with Account Select instead of minting a new, separately-
/// billed Item — see `connect_bank_sheet.dart`) or declare a manual asset
/// (gold, property, a vehicle, etc.).
enum AddToWalletChoice { connectBank, addAsset }

/// `showAddToWalletSheet(context)` — a small chooser opened by the "+" FAB on
/// both the Wallet screen's Wallet tab and the standalone `/accounts` screen.
/// Built on [showActionSheetMenu], the same sheet menu used by the Sadaqah,
/// Round Ups and Goal/Budget "..." menus.
Future<AddToWalletChoice?> showAddToWalletSheet(BuildContext context) {
  return showActionSheetMenu<AddToWalletChoice>(
    context,
    title: 'Add to Wallet',
    subtitle: 'Choose what you\'d like to add',
    headerLeading: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: context.nc.brandLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        Icons.account_balance_wallet_rounded,
        color: NafiaColors.brand,
        size: 24,
      ),
    ),
    items: [
      ActionSheetMenuItem(
        icon: Icons.add_link_rounded,
        iconBackground: NafiaColors.brand.withValues(alpha: 0.12),
        iconColor: NafiaColors.brand,
        title: 'Connect a bank',
        subtitle: 'Link a checking, savings, or credit card account',
        value: AddToWalletChoice.connectBank,
      ),
      ActionSheetMenuItem(
        icon: Icons.inventory_2_rounded,
        iconBackground: NafiaColors.brand.withValues(alpha: 0.12),
        iconColor: NafiaColors.brand,
        title: 'Add an asset',
        subtitle: 'Gold, property, a vehicle, or anything else you own',
        value: AddToWalletChoice.addAsset,
      ),
    ],
  );
}
