import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../providers/roundups_provider.dart';
import '../widgets/roundups/roundups_widgets.dart';

class RoundUpsScreen extends ConsumerStatefulWidget {
  const RoundUpsScreen({super.key});

  @override
  ConsumerState<RoundUpsScreen> createState() => _RoundUpsScreenState();
}

class _RoundUpsScreenState extends ConsumerState<RoundUpsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(roundUpsProvider.notifier).fetchOverview());
  }

  Future<void> _openSetupModal() async {
    final state = ref.read(roundUpsProvider);
    final overview = state.overview;
    final result = await showModalBottomSheet<RoundUpsSetupDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: NafiaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => RoundUpsSetupSheet(
        accounts: state.connectedAccounts,
        initialSelectedIds:
            overview?.selectedAccounts.map((a) => a.accountId).toSet() ?? {},
        initialInterval: overview?.schedule?.interval ?? 'weekly',
        initialWeeklyDay: overview?.schedule?.weeklyDay ?? 1,
      ),
    );

    if (result == null || !mounted) return;

    final success = await ref
        .read(roundUpsProvider.notifier)
        .saveSetup(
          accountIds: result.selectedAccountIds,
          interval: result.interval,
          weeklyDay: result.interval == 'weekly' ? result.weeklyDay : null,
          monthlyTiming: result.interval == 'monthly' ? 'end' : null,
        );

    if (!mounted) return;
    final error = ref.read(roundUpsProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Round ups have been updated.'
              : (error ?? 'Failed to save round ups setup.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roundUpsProvider);
    final overview = state.overview;

    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          color: NafiaColors.textPrimary,
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Round Ups',
          style: TextStyle(
            color: NafiaColors.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: state.isLoading && overview == null
          ? const Center(
              child: CircularProgressIndicator(color: NafiaColors.brand),
            )
          : RefreshIndicator(
              color: NafiaColors.brand,
              onRefresh: () =>
                  ref.read(roundUpsProvider.notifier).fetchOverview(),
              child: (overview == null || !overview.hasSetup)
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: [
                        RoundUpsEmptyState(onSetupTap: _openSetupModal),
                      ],
                    )
                  : RoundUpsLoadedView(
                      overview: overview,
                      onEditSetupTap: _openSetupModal,
                    ),
            ),
    );
  }
}
