import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// Asks what should happen to a bank's history when it's disconnected.
///
/// Returns `true` (delete the history too), `false` (keep it — history stays
/// everywhere, the balance just stops counting toward net worth), or `null`
/// on dismissal, which **abandons the disconnect entirely** — the same rule
/// every other committing sheet in this app follows (currency change, tag
/// picker, subcategory picker).
Future<bool?> showDisconnectConnectionSheet(
  BuildContext context, {
  required String institutionName,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: sheetCtx.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Disconnect $institutionName?',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: sheetCtx.nc.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This stops syncing new transactions from $institutionName. '
              'You can keep the transactions you already have, or delete them too.',
              style: TextStyle(
                fontSize: 14,
                color: sheetCtx.nc.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: () => Navigator.pop(sheetCtx, false),
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Keep data',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Recommended — history stays in Wallet and Insights',
                    style: TextStyle(fontSize: 11.5, color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => Navigator.pop(sheetCtx, true),
              style: OutlinedButton.styleFrom(
                foregroundColor: sheetCtx.nc.negative,
                side: BorderSide(
                  color: sheetCtx.nc.negative.withValues(alpha: 0.4),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Delete history',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(sheetCtx),
              style: TextButton.styleFrom(
                backgroundColor: sheetCtx.nc.muted,
                foregroundColor: sheetCtx.nc.textSecondary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Cancel',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: sheetCtx.nc.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
