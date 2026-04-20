import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';

class AccountsSummaryCard extends ConsumerStatefulWidget {
  const AccountsSummaryCard({super.key});

  @override
  ConsumerState<AccountsSummaryCard> createState() =>
      _AccountsSummaryCardState();
}

class _AccountsSummaryCardState extends ConsumerState<AccountsSummaryCard> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(accountsProvider.notifier).fetch());
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);
    final accounts = accountsState.accounts;

    // Group by institution
    final Map<String, Color> institutions = {};
    for (final a in accounts) {
      institutions.putIfAbsent(a.institution, () => a.color);
    }

    if (accountsState.isLoading && accounts.isEmpty) {
      return const _LoadingState();
    }

    if (institutions.isEmpty) {
      return _EmptyState(onTap: () => context.push('/accounts'));
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ...institutions.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _InstitutionChip(name: e.key, color: e.value),
            ),
          ),
          _AddChip(onTap: () => context.push('/accounts')),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 40,
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: NafiaColors.brand,
            ),
          ),
          SizedBox(width: 10),
          Text(
            'Loading accounts…',
            style: TextStyle(fontSize: 13, color: NafiaColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onTap;

  const _EmptyState({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: NafiaColors.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: NafiaColors.border),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 16, color: NafiaColors.brand),
            SizedBox(width: 8),
            Text(
              'Connect a bank',
              style: TextStyle(
                fontSize: 13,
                color: NafiaColors.brand,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstitutionChip extends StatelessWidget {
  final String name;
  final Color color;

  const _InstitutionChip({required this.name, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: const Icon(
              Icons.account_balance_outlined,
              color: Colors.white,
              size: 11,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            name,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddChip extends StatelessWidget {
  final VoidCallback onTap;

  const _AddChip({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: NafiaColors.brand.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: NafiaColors.brand.withValues(alpha: 0.20),
            style: BorderStyle.solid,
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 14, color: NafiaColors.brand),
            SizedBox(width: 4),
            Text(
              'Add',
              style: TextStyle(
                fontSize: 13,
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
