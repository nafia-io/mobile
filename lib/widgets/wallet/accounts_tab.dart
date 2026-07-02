import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/account.dart';
import '../../providers/accounts_provider.dart';

class AccountsTab extends StatelessWidget {
  final AccountsState accountsState;
  final bool isLinking;
  final VoidCallback onLinkTap;

  const AccountsTab({
    super.key,
    required this.accountsState,
    required this.isLinking,
    required this.onLinkTap,
  });

  @override
  Widget build(BuildContext context) {
    final accounts = accountsState.accounts;

    if (accountsState.isLoading && accounts.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: NafiaColors.brand),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
      children: [
        ...accounts.map(
          (a) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _WalletAccountCard(
              account: a,
              isSyncing: accountsState.syncingItemIds.contains(a.itemId),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _ConnectAccountButton(isLoading: isLinking, onTap: onLinkTap),
        const SizedBox(height: 16),
        const _SecurityInfoCard(),
      ],
    );
  }
}

// ── Account card ──────────────────────────────────────────────────────────────

class _WalletAccountCard extends StatelessWidget {
  final Account account;
  final bool isSyncing;

  const _WalletAccountCard({
    required this.account,
    required this.isSyncing,
  });

  static IconData _accountIcon(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit')) return Icons.credit_card_rounded;
    if (t.contains('invest') || t.contains('brokerage')) {
      return Icons.trending_up_rounded;
    }
    if (t.contains('saving')) return Icons.savings_rounded;
    return Icons.account_balance_wallet_rounded;
  }

  static Color _accountColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit')) return const Color(0xFFEF4444);
    if (t.contains('invest') || t.contains('brokerage')) {
      return const Color(0xFF7C3AED);
    }
    if (t.contains('saving')) return const Color(0xFF0EA5E9);
    return const Color(0xFF0D9488);
  }

  static String _accountTypeLabel(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit')) return 'Credit';
    if (t.contains('invest') || t.contains('brokerage')) return 'Investment';
    if (t.contains('saving')) return 'Savings';
    return 'Checking';
  }

  @override
  Widget build(BuildContext context) {
    final isCredit = account.balance < 0;
    final color = _accountColor(account.type);
    final icon = _accountIcon(account.type);
    final typeLabel = _accountTypeLabel(account.type);
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account.institution,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ),
                    const Text(
                      ' ···',
                      style: TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                    Text(
                      account.mask,
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (isSyncing)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: NafiaColors.brand,
                  ),
                )
              else
                Text(
                  '${isCredit ? '-' : ''}${currFmt.format(account.balance.abs())}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isCredit
                        ? NafiaColors.negative
                        : NafiaColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
              const SizedBox(height: 3),
              Text(
                typeLabel,
                style: const TextStyle(
                  fontSize: 12,
                  color: NafiaColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Connect button ────────────────────────────────────────────────────────────

class _ConnectAccountButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onTap;

  const _ConnectAccountButton({
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: NafiaColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: NafiaColors.brand.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
        child: isLoading
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: NafiaColors.brand,
                  ),
                ),
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, color: NafiaColors.brand, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Connect Account via Plaid',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: NafiaColors.brand,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ── Security info card ────────────────────────────────────────────────────────

class _SecurityInfoCard extends StatelessWidget {
  const _SecurityInfoCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: NafiaColors.brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: NafiaColors.brand.withValues(alpha: 0.14),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: NafiaColors.brand, size: 18),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bank-level security',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.brand,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'We use Plaid to securely connect your accounts. Your credentials are never stored.',
                  style: TextStyle(
                    fontSize: 12,
                    color: NafiaColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
