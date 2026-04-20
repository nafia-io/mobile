import 'package:flutter/material.dart';
import '../config/theme.dart';

class TransactionFilterList extends StatelessWidget {
  final List<String> accounts;
  final String selectedAccount;
  final ValueChanged<String> onAccountSelected;

  const TransactionFilterList({
    super.key,
    required this.accounts,
    required this.selectedAccount,
    required this.onAccountSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: accounts.map((account) {
          final isSelected = selectedAccount == account;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => onAccountSelected(account),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? NafiaColors.brand : NafiaColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? NafiaColors.brand : NafiaColors.border,
                    width: 1.5,
                  ),
                  boxShadow: isSelected ? NafiaShadows.brandGlow() : null,
                ),
                child: Text(
                  account,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? Colors.white
                        : NafiaColors.textSecondary,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
