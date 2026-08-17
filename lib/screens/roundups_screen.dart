import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../providers/roundups_provider.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/confirmation_sheet.dart';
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

  Future<void> _openSetup() async {
    await context.push('/insights/round-ups/configure');
    // saveSetup already refetches the overview on success; this covers the
    // case where the user backed out without saving.
    if (mounted) ref.read(roundUpsProvider.notifier).fetchOverview();
  }

  Future<void> _openOptionsSheet(bool skipNextCharge) async {
    final action = await showRoundUpsOptionsSheet(context, skipNextCharge: skipNextCharge);
    if (!mounted || action == null) return;
    switch (action) {
      case RoundUpsMenuAction.toggleSkip:
        _skipNextCharge(skipNextCharge);
      case RoundUpsMenuAction.deactivate:
        _deactivate();
    }
  }

  Future<void> _skipNextCharge(bool alreadySkipped) async {
    if (alreadySkipped) {
      final ok = await ref.read(roundUpsProvider.notifier).skipNextCharge(skip: false);
      if (!ok && mounted) _showError('Could not undo the skip');
      return;
    }
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Skip Next Charge',
      body:
          "This month's round-up won't be charged. Your accumulated total stays as-is and carries over to the following month.",
      confirmLabel: 'Skip It',
    );
    if (confirmed == true) {
      final ok = await ref.read(roundUpsProvider.notifier).skipNextCharge();
      if (!ok && mounted) _showError('Could not skip the next charge');
    }
  }

  Future<void> _deactivate() async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Turn Off Round Ups',
      body:
          'This stops all future reminders and charges. Your current setup will be removed — you can set it up again anytime.',
      confirmLabel: 'Turn Off',
      destructive: true,
    );
    if (confirmed == true) {
      final ok = await ref.read(roundUpsProvider.notifier).deactivate();
      if (!ok && mounted) _showError('Could not turn off round-ups');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: NafiaColors.negative),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roundUpsProvider);
    final overview = state.overview;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          color: context.nc.textPrimary,
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Round Ups',
          style: TextStyle(
            color: context.nc.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (overview != null && overview.hasSetup)
            IconButton(
              icon: Icon(Icons.more_vert_rounded, color: context.nc.textPrimary),
              onPressed: () => _openOptionsSheet(overview.skipNextCharge),
            ),
        ],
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
                  // A plain, un-padded centered empty state — this screen has
                  // no bottom nav bar to compensate for (it's pushed on the
                  // root navigator, not a ScaffoldWithNavBar branch), so
                  // NavAwareEmptyState's nav-bar-clearance padding would
                  // actually push this off-center rather than fix it.
                  ? CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Center(
                              child: AppEmptyState(
                                icon: Icons.currency_exchange_rounded,
                                accentColor: const Color(0xFF047857),
                                title: 'Set up Round Ups',
                                message: 'Select the accounts you want to track and choose when your accumulated round ups should be charged.',
                                buttonLabel: 'Set Up Round Ups',
                                onButtonTap: _openSetup,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : RoundUpsLoadedView(
                      overview: overview,
                      onEditSetupTap: _openSetup,
                    ),
            ),
    );
  }
}
