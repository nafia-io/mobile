import 'package:flutter/material.dart';
import '../config/theme.dart';

class EmptyAccounts extends StatelessWidget {
  final VoidCallback onLinkAccount;

  const EmptyAccounts({super.key, required this.onLinkAccount});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: NafiaGradients.brandSoft,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.account_balance_outlined,
                color: Colors.white,
                size: 36,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'No accounts linked',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Connect your bank account to start tracking your finances automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: NafiaColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
            GestureDetector(
              onTap: onLinkAccount,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  gradient: NafiaGradients.brand,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: NafiaShadows.brandGlow(),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_link_rounded, color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Link Account',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
