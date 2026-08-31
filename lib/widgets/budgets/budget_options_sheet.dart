import 'package:flutter/material.dart';
import '../../config/theme.dart';

enum BudgetMenuAction { edit, delete }

/// The category detail screen's "..." menu for an existing budget — a
/// bottom sheet, not a PopupMenuButton, matching the app's sheet-driven
/// pattern everywhere else (`showGoalOptionsSheet`, `showConfirmationSheet`)
/// rather than a dated dropdown.
Future<BudgetMenuAction?> showBudgetOptionsSheet(BuildContext context) {
  return showModalBottomSheet<BudgetMenuAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _BudgetOptionsSheet(),
  );
}

class _BudgetOptionsSheet extends StatelessWidget {
  const _BudgetOptionsSheet();

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Budget Options',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 20),
          _BudgetMenuRow(
            icon: Icons.edit_outlined,
            iconBg: NafiaColors.brand.withValues(alpha: 0.10),
            iconColor: NafiaColors.brand,
            title: 'Edit Budget',
            subtitle: 'Change the monthly limit',
            onTap: () => Navigator.of(context).pop(BudgetMenuAction.edit),
          ),
          Divider(height: 1, color: context.nc.borderLight),
          _BudgetMenuRow(
            icon: Icons.delete_outline_rounded,
            iconBg: NafiaColors.negativeSurface,
            iconColor: NafiaColors.negative,
            title: 'Remove Budget',
            subtitle: 'Stop tracking a limit for this category',
            onTap: () => Navigator.of(context).pop(BudgetMenuAction.delete),
          ),
        ],
      ),
    );
  }
}

class _BudgetMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _BudgetMenuRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
