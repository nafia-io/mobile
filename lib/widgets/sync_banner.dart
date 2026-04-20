import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';

class SyncBanner extends StatelessWidget {
  final Set<String> syncingItemIds;
  final AccountsState accountsState;

  const SyncBanner({
    super.key,
    required this.syncingItemIds,
    required this.accountsState,
  });

  @override
  Widget build(BuildContext context) {
    if (syncingItemIds.isEmpty) return const SizedBox.shrink();

    final names = accountsState.accounts
        .where((a) => syncingItemIds.contains(a.itemId))
        .map((a) => a.institution)
        .toSet()
        .toList();
    final label = names.isEmpty
        ? 'Syncing transactions\u2026'
        : 'Syncing ${names.join(', ')}\u2026';

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: NafiaColors.brand.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NafiaColors.brand.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: NafiaColors.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: NafiaColors.brand,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
