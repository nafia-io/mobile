import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../widgets/net_worth_card.dart';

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
            child: _HomeHeader(onSettingsTap: () => context.go('/settings')),
          ),

          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
            sliver: SliverToBoxAdapter(child: NetWorthCard()),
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
                            gradient: NafiaGradients.brandSoft,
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
                              colors: [Color(0xFFE879F9), Color(0xFFDB2777)],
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
                              colors: [Color(0xFF059669), Color(0xFF0D9488)],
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
              child: Column(
                spacing: 8,
                children: [
                  _ActionCard(
                    title: 'Transactions',
                    subtitle: 'Open activity',
                    icon: Icons.receipt_long_rounded,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFEAF2FF), Color(0xFFDDEBFF)],
                    ),
                    accent: const Color(0xFF1D4ED8),
                    onTap: () => context.go('/transactions'),
                    fullWidth: true,
                  ),
                  _ActionCard(
                    title: 'Accounts',
                    subtitle: 'Link or review banks',
                    icon: Icons.account_balance_rounded,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFF5E8), Color(0xFFFFEDD1)],
                    ),
                    accent: const Color(0xFFB45309),
                    onTap: () => context.push('/accounts'),
                    fullWidth: true,
                  ),
                  _ActionCard(
                    title: 'Budgets',
                    subtitle: 'Plan & track spending',
                    icon: Icons.pie_chart_rounded,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFEDE9FE), Color(0xFFDDD6FE)],
                    ),
                    accent: const Color(0xFF7C3AED),
                    onTap: () => context.go('/budget'),
                    fullWidth: true,
                  ),
                  _ActionCard(
                    title: 'Goals',
                    subtitle: 'Set your targets',
                    icon: Icons.flag_rounded,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFEEF2), Color(0xFFFFDCE6)],
                    ),
                    accent: const Color(0xFFBE185D),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Goals screen coming soon'),
                        ),
                      );
                    },
                    fullWidth: true,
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
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: Colors.white, size: 16),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final Color accent;
  final VoidCallback onTap;
  final bool fullWidth;

  const _ActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.accent,
    required this.onTap,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final overlayColor = accent.withValues(alpha: 0.10);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
              color: Color(0x100F172A),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
          border: Border.all(color: accent.withValues(alpha: 0.15)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return overlayColor;
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return overlayColor.withValues(alpha: 0.06);
            }
            return Colors.transparent;
          }),
          splashColor: overlayColor,
          highlightColor: overlayColor,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: fullWidth
                ? Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: accent, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: accent,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: accent.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: accent.withValues(alpha: 0.5),
                        size: 18,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: accent, size: 18),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: accent,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: accent.withValues(alpha: 0.78),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
