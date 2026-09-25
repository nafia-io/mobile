import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../action_sheet_menu.dart';

enum BudgetMenuAction { edit, delete }

/// The category detail screen's "..." menu for an existing budget — a
/// bottom sheet, not a PopupMenuButton, matching the app's sheet-driven
/// pattern everywhere else (`showGoalOptionsSheet`, `showConfirmationSheet`)
/// rather than a dated dropdown.
Future<BudgetMenuAction?> showBudgetOptionsSheet(BuildContext context) {
  return showActionSheetMenu<BudgetMenuAction>(
    context,
    title: 'Budget Options',
    isScrollControlled: true,
    items: [
      ActionSheetMenuItem(
        icon: Icons.edit_outlined,
        iconBackground: NafiaColors.brand.withValues(alpha: 0.10),
        iconColor: NafiaColors.brand,
        title: 'Edit Budget',
        subtitle: 'Change the monthly limit',
        value: BudgetMenuAction.edit,
      ),
      ActionSheetMenuItem(
        icon: Icons.delete_outline_rounded,
        iconBackground: context.nc.negativeSurface,
        iconColor: context.nc.negative,
        title: 'Remove Budget',
        subtitle: 'Stop tracking a limit for this category',
        value: BudgetMenuAction.delete,
      ),
    ],
  );
}
