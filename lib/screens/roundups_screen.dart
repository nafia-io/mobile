import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/roundups.dart';
import '../providers/roundups_provider.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/navigation/header_back_button.dart';
import '../widgets/roundups/roundups_widgets.dart';
import '../widgets/top_toast.dart';
import 'round_up_setup_screen.dart';

/// Round Ups: the overview once set up; until then, straight into setup with no placeholder.
class RoundUpsScreen extends ConsumerStatefulWidget {
  const RoundUpsScreen({super.key});

  @override
  ConsumerState<RoundUpsScreen> createState() => _RoundUpsScreenState();
}

class _RoundUpsScreenState extends ConsumerState<RoundUpsScreen> {
  /// Kept on screen while it is being turned off, so the setup doesn't flash in before we leave.
  RoundUpsOverview? _leavingWith;

  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(roundUpsProvider.notifier).fetchOverview());
  }

  /// One setup question, pre-filled: 0 accounts, 1 where it goes, 2 payment card.
  Future<void> _edit(int step) async {
    await context.push('/insights/round-ups/configure?step=$step');
    if (mounted) ref.read(roundUpsProvider.notifier).fetchOverview();
  }

  Future<void> _openOptions() async {
    final overview = ref.read(roundUpsProvider).overview;
    if (overview == null) return;
    final action = await showRoundUpsOptionsSheet(context, overview: overview);
    if (!mounted || action == null) return;
    switch (action) {
      case RoundUpsMenuAction.editAccounts:
        _edit(0);
      case RoundUpsMenuAction.editFunds:
        _edit(1);
      case RoundUpsMenuAction.editPayment:
        _edit(2);
      case RoundUpsMenuAction.toggleSkip:
        overview.skipNextCharge ? _undoSkip() : _skip();
      case RoundUpsMenuAction.deactivate:
        _deactivate();
    }
  }

  Future<void> _skip() async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Skip the next charge?',
      body:
          'Nothing is charged on the next charge date, and the round-ups it would collect are let go. '
          'Anything you spend from now on still adds up as usual.',
      confirmLabel: 'Skip it',
    );
    if (confirmed != true) return;
    final ok = await ref.read(roundUpsProvider.notifier).skipNextCharge();
    if (!ok && mounted) showTopToast(context, message: 'Could not skip the next charge');
  }

  Future<void> _undoSkip() async {
    final ok = await ref.read(roundUpsProvider.notifier).skipNextCharge(skip: false);
    if (!ok && mounted) showTopToast(context, message: 'Could not undo the skip');
  }

  /// Tries the declined charge again, on the card it is set to now.
  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final result = await ref.read(roundUpsProvider.notifier).retry();
    if (!mounted) return;
    setState(() => _retrying = false);
    final message = switch (result) {
      RoundUpRetryResult.succeeded => 'Sent. May Allah accept it from you.',
      RoundUpRetryResult.failed => 'The card was declined again. Nothing was charged.',
      RoundUpRetryResult.changeCard => 'This card has no retries left. Change the card to try again.',
      RoundUpRetryResult.nothingToRetry => 'There’s nothing waiting to be charged.',
      null => 'Could not retry. Check your connection and try again.',
    };
    showTopToast(context, message: message);
  }

  Future<void> _deactivate() async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Turn off round ups?',
      body: 'This stops all future reminders and charges. Your setup is kept, so you can turn them back on anytime.',
      confirmLabel: 'Turn off',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _leavingWith = ref.read(roundUpsProvider).overview);
    final ok = await ref.read(roundUpsProvider.notifier).deactivate();
    if (!mounted) return;
    if (!ok) {
      setState(() => _leavingWith = null);
      showTopToast(context, message: 'Could not turn off round ups');
      return;
    }
    // The toast lives in the root overlay, so it outlasts this route.
    showTopToast(context, message: 'Round ups are off. You won’t be charged for them again.');
    popOrGoHome(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roundUpsProvider);
    final overview = _leavingWith ?? state.overview;
    if (overview != null && !overview.hasSetup) {
      return RoundUpSetupScreen(
        inline: true,
        onSaved: (message) {
          if (mounted) showTopToast(context, message: message);
        },
      );
    }

    final Widget body;
    if (overview == null) {
      body = state.error != null && !state.isLoading
          ? Center(child: FetchErrorState(onRetry: () => ref.read(roundUpsProvider.notifier).fetchOverview()))
          : const RoundUpsSkeleton();
    } else {
      body = RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: () => ref.read(roundUpsProvider.notifier).fetchOverview(),
        child: RoundUpsLoadedView(
          overview: overview,
          onEdit: _edit,
          onUndoSkip: _undoSkip,
          onRetry: _retry,
          retrying: _retrying,
        ),
      );
    }
    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Round Ups'),
      floatingActionButton: overview == null
          ? null
          : Semantics(
              button: true,
              label: 'Round Ups options',
              excludeSemantics: true,
              child: FloatingAddButton(
                key: const Key('roundups-options'),
                icon: Icons.edit_rounded,
                enabled: _leavingWith == null,
                subscriptionLocked: false,
                onTap: _openOptions,
              ),
            ),
      body: body,
    );
  }
}
