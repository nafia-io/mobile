import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../widgets/insights/recurring_tab.dart';
import '../widgets/nafia_app_bar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Recurring Screen
//
// The "Active Subscriptions" list used to be the 4th tab on the Reports
// screen (`/insights?tab=recurring`). Pulled out into its own destination —
// pushed from Home the same way Budgets and Goals are — instead of being
// buried behind a tab swipe.
// ─────────────────────────────────────────────────────────────────────────────

class RecurringScreen extends ConsumerStatefulWidget {
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  @override
  void initState() {
    super.initState();
    // Accounts are normally already warm from StartupPrefetch by the time
    // this screen opens, but a user who lands here first (never having
    // visited Wallet) needs this fallback — ported as-is from the old
    // Reports screen's Recurring tab.
    Future.microtask(() {
      final accts = ref.read(accountsProvider);
      if (!accts.isLoading && accts.isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Recurring'),
      body: RecurringTab(accountsState: accountsState),
    );
  }
}
