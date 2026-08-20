import 'dart:async';
import 'package:flutter/material.dart';
import 'package:plaid_flutter/plaid_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../providers/sync_poller_provider.dart';
import '../services/api_service.dart';
import '../widgets/account_card.dart';
import '../widgets/app_empty_state.dart';

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _isLoading = false;
  StreamSubscription<LinkEvent>? _streamEvent;
  StreamSubscription<LinkExit>? _streamExit;
  StreamSubscription<LinkSuccess>? _streamSuccess;

  @override
  void initState() {
    super.initState();
    _streamSuccess = PlaidLink.onSuccess.listen(_onPlaidSuccess);
    _streamEvent = PlaidLink.onEvent.listen(_onPlaidEvent);
    _streamExit = PlaidLink.onExit.listen(_onPlaidExit);
    Future.microtask(() => ref.read(accountsProvider.notifier).fetch());
  }

  @override
  void dispose() {
    _streamSuccess?.cancel();
    _streamEvent?.cancel();
    _streamExit?.cancel();
    super.dispose();
  }

  Future<void> _startPlaidLink() async {
    setState(() => _isLoading = true);
    try {
      final linkToken = await ApiService.createLinkToken();
      final config = LinkTokenConfiguration(token: linkToken);
      await PlaidLink.create(configuration: config);
      await PlaidLink.open();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onPlaidSuccess(LinkSuccess event) async {
    setState(() => _isLoading = true);
    try {
      await ApiService.exchangePublicToken(event.publicToken);
      await ref.read(accountsProvider.notifier).fetch();
      ref.read(syncPollerProvider.notifier).startPolling();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account linked! Transactions are syncing.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onPlaidEvent(LinkEvent event) =>
      debugPrint('Plaid Event: ${event.name}');

  void _onPlaidExit(LinkExit event) {
    if (event.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Plaid exited: ${event.error?.message}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);
    final accounts = accountsState.accounts;
    final syncingItemIds = accountsState.syncingItemIds;

    ref.listen<AccountsState>(accountsProvider, (prev, next) {
      if (prev?.error == null && next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to retrieve accounts.')),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      floatingActionButton: FloatingActionButton(
        onPressed: _isLoading ? null : _startPlaidLink,
        backgroundColor: NafiaColors.brand,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: _isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.add_link_rounded, size: 26),
      ),
      body: accountsState.isLoading && accounts.isEmpty
          ? const Center(
              child: CircularProgressIndicator(color: NafiaColors.brand),
            )
          : accountsState.error != null && accounts.isEmpty
          ? RefreshIndicator(
              color: NafiaColors.brand,
              onRefresh: () => ref.read(accountsProvider.notifier).fetch(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.65,
                    child: const Center(child: _ErrorPlaceholder()),
                  ),
                ],
              ),
            )
          : accounts.isEmpty
          ? Center(
              child: AppEmptyState(
                icon: Icons.account_balance_outlined,
                title: 'No accounts linked',
                message: 'Connect your bank account to start tracking your finances automatically.',
                buttonLabel: 'Link Account',
                onButtonTap: _startPlaidLink,
              ),
            )
          : RefreshIndicator(
              color: NafiaColors.brand,
              onRefresh: () => ref.read(accountsProvider.notifier).fetch(),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                itemCount: accounts.length,
                separatorBuilder: (_, i) => const SizedBox(height: 14),
                itemBuilder: (_, i) => AccountCard(
                  account: accounts[i],
                  isSyncing: syncingItemIds.contains(accounts[i].itemId),
                ),
              ),
            ),
    );
  }
}

class _ErrorPlaceholder extends StatelessWidget {
  const _ErrorPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: context.nc.muted,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.cloud_off_rounded,
            size: 28,
            color: context.nc.textMuted,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Looks like the server went on Umrah.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Swipe down and try again, inshaAllah.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: context.nc.textMuted,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}
