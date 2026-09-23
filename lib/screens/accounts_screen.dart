import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/accounts_provider.dart';
import '../providers/subscription_provider.dart';
import '../services/plaid_link_flow.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';
import '../widgets/wallet/accounts_tab.dart';

/// The standalone `/accounts` route (Settings, Home's net-worth tap) — shares
/// [AccountsTab] with the Wallet screen's Accounts tab rather than
/// maintaining a second copy of the net-worth hero / Cash / Credit cards
/// layout.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _isLinking = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ref.read(accountsProvider).isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
    });
  }

  Future<void> _link() async {
    setState(() => _isLinking = true);
    final result = await startPlaidLink(ref);
    if (!mounted) return;
    setState(() => _isLinking = false);
    switch (result.outcome) {
      case PlaidLinkOutcome.linked:
        showTopToast(context, message: 'Account linked! Transactions are syncing.');
        break;
      case PlaidLinkOutcome.cancelled:
        break;
      case PlaidLinkOutcome.error:
        showTopToast(context, message: result.errorMessage ?? 'Could not connect. Try again.');
        break;
      case PlaidLinkOutcome.limitReached:
        showTopToast(context, message: result.errorMessage ?? 'You have reached this month\'s bank connection limit.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);

    ref.listen<AccountsState>(accountsProvider, (prev, next) {
      if (prev?.error == null && next.error != null) {
        showTopToast(context, message: 'Unable to retrieve accounts.');
      }
    });

    return Scaffold(
      appBar: const NafiaAppBar(title: 'Accounts'),
      floatingActionButton: FloatingAddButton(
        icon: Icons.add_link_rounded,
        enabled: !_isLinking && !ref.watch(isReadOnlyProvider),
        subscriptionLocked: ref.watch(isReadOnlyProvider),
        onTap: _link,
      ),
      body: AccountsTab(
        accountsState: accountsState,
        onRefresh: () => ref.read(accountsProvider.notifier).fetch(),
      ),
    );
  }
}
