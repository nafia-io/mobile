import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../services/push/push_service.dart';

/// How the priming sheet closed.
enum NotificationPrimingResult {
  /// "Enable" was tapped and the OS granted permission.
  granted,

  /// "Enable" was tapped but the OS did not grant permission (denied, or
  /// already was).
  requestDenied,

  /// "Not now" was tapped — a deliberate, explicit decline. Distinct from
  /// [dismissed] because only this case owes the user a confirmation that
  /// we heard them and won't ask again (see `HomeScreen`'s toast).
  declined,

  /// The sheet closed without an explicit choice — swipe-down or a tap
  /// outside it. Treated the same as [declined] for "don't ask again"
  /// purposes (see `HomeScreen`'s "already asked" flag, set unconditionally
  /// regardless of how the sheet closed), but doesn't get its own toast:
  /// the user didn't make a deliberate choice worth confirming back to them.
  dismissed,
}

/// Shown once, after a user's first successful login (never on every login —
/// see `HomeScreen`'s "already asked" flag), explaining what Nafia would
/// notify about before the OS prompt is spent. Only the "Enable" button
/// calls [PushService.requestPermission] — the system prompt shows exactly
/// once per iOS install, so it must never fire from a cold, unexplained ask.
Future<NotificationPrimingResult> showNotificationPrimingSheet(
  BuildContext context,
) async {
  final result = await showModalBottomSheet<NotificationPrimingResult>(
    context: context,
    useRootNavigator: true,
    isDismissible: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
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
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: NafiaColors.brand,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Stay in the loop, inshaAllah',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: sheetCtx.nc.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Turn on notifications so Nafia can let you know what matters, right when it happens.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: sheetCtx.nc.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            _PrimingBullet(
              icon: Icons.account_balance_wallet_outlined,
              text: 'New transactions and payments',
            ),
            const SizedBox(height: 12),
            _PrimingBullet(
              icon: Icons.pie_chart_outline_rounded,
              text: 'Budget alerts before you overspend',
            ),
            const SizedBox(height: 12),
            _PrimingBullet(
              icon: Icons.mosque_outlined,
              text: 'Zakat reminders and giving updates',
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: () async {
                final permission = await PushService.requestPermission();
                if (sheetCtx.mounted) {
                  Navigator.pop(
                    sheetCtx,
                    permission == NotificationPermissionResult.granted
                        ? NotificationPrimingResult.granted
                        : NotificationPrimingResult.requestDenied,
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: const Text(
                'Enable notifications',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () =>
                  Navigator.pop(sheetCtx, NotificationPrimingResult.declined),
              style: TextButton.styleFrom(
                backgroundColor: sheetCtx.nc.muted,
                foregroundColor: sheetCtx.nc.textSecondary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Not now',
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
  return result ?? NotificationPrimingResult.dismissed;
}

class _PrimingBullet extends StatelessWidget {
  final IconData icon;
  final String text;

  const _PrimingBullet({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: context.nc.muted,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 18, color: NafiaColors.brand),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: context.nc.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
