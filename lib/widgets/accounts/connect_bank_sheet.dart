import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/bank_connection.dart';
import '../../models/link_quota.dart';
import '../action_sheet_menu.dart';
import 'bank_icon.dart';
import 'link_quota_meter.dart';

/// The result of [showConnectBankSheet] — either the user picked one of
/// their existing, still-live bank connections (add an account to it via
/// update-mode Link, reusing the existing, already-billed Item) or they
/// chose to connect a brand-new bank (a fresh Plaid Link, which may mint a
/// new, separately-billed Item).
sealed class ConnectBankChoice {
  const ConnectBankChoice();
}

class ConnectBankChoiceExisting extends ConnectBankChoice {
  const ConnectBankChoiceExisting(this.connection);
  final BankConnection connection;
}

class ConnectBankChoiceNew extends ConnectBankChoice {
  const ConnectBankChoiceNew();
}

/// "Connect a bank" — if the user has one or more live connections already,
/// this sheet lists them (tapping one adds an account to that bank via
/// update-mode Link, never minting a second, separately-billed Item) plus a
/// small "Connect a new bank" button at the bottom. The button is
/// deliberately understated relative to the existing-bank rows — the whole
/// point of this sheet is to nudge the user toward reusing a connection
/// they already have rather than defaulting to a brand-new (billed) one.
///
/// If [connections] is empty, callers should skip this sheet entirely and
/// go straight to a new-bank Link — unless [quota] says a new bank can't be
/// connected, in which case this sheet is what explains why.
Future<ConnectBankChoice?> showConnectBankSheet(
  BuildContext context,
  List<BankConnection> connections, {
  LinkQuota? quota,
}) {
  return showModalBottomSheet<ConnectBankChoice>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      final bottom = MediaQuery.paddingOf(sheetCtx).bottom;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ActionSheetMenuHeader(
              title: 'Connect a bank',
              subtitle: connections.isEmpty
                  ? 'You\'ve reached your bank connection limit'
                  : 'Choose a bank you\'ve already connected, or add a new one',
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: sheetCtx.nc.brandLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.add_link_rounded,
                  color: NafiaColors.brand,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (quota != null) ...[
              LinkQuotaMeter(quota: quota),
              const SizedBox(height: 16),
            ],
            for (var i = 0; i < connections.length; i++) ...[
              if (i > 0) Divider(height: 1, color: sheetCtx.nc.borderLight),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => Navigator.of(
                    sheetCtx,
                  ).pop(ConnectBankChoiceExisting(connections[i])),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        BankIcon(connection: connections[i]),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            connections[i].displayName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: sheetCtx.nc.textPrimary,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: sheetCtx.nc.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (quota != null && !quota.canLink) ...[
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lock_clock_rounded,
                    size: 18,
                    color: sheetCtx.nc.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      quota.fullMessage,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: sheetCtx.nc.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (connections.isNotEmpty) ...[
              const SizedBox(height: 16),
              Center(
                child: TextButton.icon(
                  onPressed: () =>
                      Navigator.of(sheetCtx).pop(const ConnectBankChoiceNew()),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Connect a new bank'),
                  style: TextButton.styleFrom(
                    foregroundColor: sheetCtx.nc.textMuted,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}
