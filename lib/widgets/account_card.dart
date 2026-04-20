import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/account.dart';

class AccountCard extends StatelessWidget {
  final Account account;
  final bool isSyncing;

  const AccountCard({
    super.key,
    required this.account,
    required this.isSyncing,
  });

  @override
  Widget build(BuildContext context) {
    final isCredit = account.balance < 0;
    final currencyFormat = NumberFormat.simpleCurrency(name: account.currency);

    return Container(
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top row ────────────────────────────────────────────────────
          Row(
            children: [
              // Institution avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: account.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.account_balance_outlined,
                  color: account.color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.institution,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: NafiaColors.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${account.name} ••••${account.mask}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSyncing)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: NafiaColors.brand.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: NafiaColors.brand,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Syncing',
                        style: TextStyle(
                          fontSize: 12,
                          color: NafiaColors.brand,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),

          // ── Balance ────────────────────────────────────────────────────
          Container(height: 1, color: NafiaColors.borderLight),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isCredit ? 'Current Balance' : 'Available Balance',
                    style: const TextStyle(
                      fontSize: 12,
                      color: NafiaColors.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    currencyFormat.format(account.balance.abs()),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 26,
                      color: NafiaColors.textPrimary,
                      letterSpacing: -1.0,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isCredit
                      ? NafiaColors.negativeSurface
                      : NafiaColors.positiveSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isCredit ? 'Credit' : 'Checking',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isCredit
                        ? NafiaColors.negative
                        : NafiaColors.positive,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
