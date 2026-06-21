import 'dart:async';
import 'package:flutter/material.dart';
import 'package:plaid_flutter/plaid_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../providers/sync_poller_provider.dart';
import '../services/api_service.dart';
import '../widgets/account_card.dart';
import '../widgets/empty_accounts.dart';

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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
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
      // Start polling — fires every 4s, cascades a full refresh when sync completes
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: _startPlaidLink,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: NafiaGradients.brand,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
      body: (_isLoading || accountsState.isLoading)
          ? const Center(
              child: CircularProgressIndicator(color: NafiaColors.brand),
            )
          : accounts.isEmpty
          ? EmptyAccounts(onLinkAccount: _startPlaidLink)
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
