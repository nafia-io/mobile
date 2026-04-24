import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../widgets/income_expenses_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(accountsProvider.notifier).fetch();
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);
    final hasAccounts = accountsState.accounts.isNotEmpty;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _HomeHeader(onSettingsTap: () => context.push('/settings')),
          ),

          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
            sliver: SliverToBoxAdapter(child: IncomeExpensesCard()),
          ),

          if (!hasAccounts)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverToBoxAdapter(
                child: _SetupNudge(onTap: () => context.push('/accounts')),
              ),
            ),

          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  SizedBox(
                    height: 112,
                    child: Row(
                      children: [
                        Expanded(
                          child: _GivingOptionCard(
                            title: 'Zakat',
                            subtitle: 'Calculate & give',
                            icon: Icons.auto_graph_rounded,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE8F5EA), Color(0xFFD6ECDD)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            onTap: () => context.push('/budget/zakat'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _GivingOptionCard(
                            title: 'Sadaqah',
                            subtitle: 'New or manage',
                            icon: Icons.favorite_rounded,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF7EEE4), Color(0xFFEDDCC7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            onTap: () => context.push('/budget/sadaqah'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _GivingOptionCard(
                            title: 'Round Ups',
                            subtitle: 'Track & settle',
                            icon: Icons.currency_exchange_rounded,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE7F1F8), Color(0xFFD4E5F2)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            onTap: () => context.push('/budget/round-ups'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            sliver: SliverToBoxAdapter(
              child: _ActionGroup(
                items: [
                  _ActionGroupItem(
                    title: 'Transactions',
                    subtitle: 'Open activity',
                    icon: Icons.receipt_long_rounded,
                    onTap: () => context.go('/transactions'),
                  ),
                  _ActionGroupItem(
                    title: 'Accounts',
                    subtitle: 'Link or review banks',
                    icon: Icons.account_balance_rounded,
                    onTap: () => context.push('/accounts'),
                  ),
                  _ActionGroupItem(
                    title: 'Budgets',
                    subtitle: 'Plan & track spending',
                    icon: Icons.pie_chart_rounded,
                    onTap: () => context.go('/budget'),
                  ),
                  _ActionGroupItem(
                    title: 'Goals',
                    subtitle: 'Set your targets',
                    icon: Icons.flag_rounded,
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Goals screen coming soon'),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final VoidCallback onSettingsTap;

  const _HomeHeader({required this.onSettingsTap});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
        child: Row(
          children: [
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) =>
                  NafiaGradients.brand.createShader(bounds),
              child: const Text(
                'nafia',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.0,
                ),
              ),
            ),
            const Spacer(),
            Material(
              color: NafiaColors.surface,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onSettingsTap,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: NafiaColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: NafiaShadows.card,
                  ),
                  child: const Icon(
                    Icons.settings_outlined,
                    color: NafiaColors.textSecondary,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupNudge extends StatelessWidget {
  final VoidCallback onTap;

  const _SetupNudge({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: NafiaColors.brand.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: NafiaColors.brand.withValues(alpha: 0.18),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.add_link_rounded, size: 18, color: NafiaColors.brand),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Connect a bank account to unlock all features',
                  style: TextStyle(
                    fontSize: 13,
                    color: NafiaColors.brand,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: NafiaColors.brand,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GivingOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final VoidCallback? onTap;

  const _GivingOptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: NafiaColors.textSecondary, size: 16),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: NafiaColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                color: NafiaColors.textSecondary,
                fontWeight: FontWeight.w500,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionGroup extends StatelessWidget {
  final List<_ActionGroupItem> items;

  const _ActionGroup({required this.items});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NafiaColors.border),
        boxShadow: NafiaShadows.card,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: NafiaColors.borderLight,
                ),
              _ActionGroupItemTile(item: items[index]),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionGroupItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _ActionGroupItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });
}

class _ActionGroupItemTile extends StatelessWidget {
  final _ActionGroupItem item;

  const _ActionGroupItemTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: NafiaColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  item.icon,
                  color: NafiaColors.textSecondary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: NafiaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: NafiaColors.textMuted,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
