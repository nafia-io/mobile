import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// What a rule save should do about transactions that already synced.
enum RuleApplyScope { upcomingOnly, allHistory }

/// Asked once, on Save. Returns `null` when dismissed — which **abandons the
/// save** rather than guessing, the same rule the currency-change / subcategory
/// / tag-picker sheets follow.
Future<RuleApplyScope?> showApplyRuleScopeSheet(BuildContext context) {
  return showModalBottomSheet<RuleApplyScope>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ctx.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Apply this rule to…',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ctx.nc.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'It always applies to new transactions from now on. You can also re-sort your past transactions to match.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: ctx.nc.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () =>
                    Navigator.of(ctx).pop(RuleApplyScope.upcomingOnly),
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Upcoming only',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () =>
                    Navigator.of(ctx).pop(RuleApplyScope.allHistory),
                style: TextButton.styleFrom(
                  backgroundColor: ctx.nc.muted,
                  foregroundColor: ctx.nc.textPrimary,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'All transactions',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
