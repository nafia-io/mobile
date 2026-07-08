import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:plaid_flutter/plaid_flutter.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../providers/sync_poller_provider.dart';
import '../providers/transactions_provider.dart';
import '../services/api_service.dart';
import '../widgets/islamic_header_background.dart';
import '../widgets/sliding_tab_bar.dart';
import '../widgets/wallet/accounts_tab.dart';
import '../widgets/wallet/transactions_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Wallet Screen  (Accounts + Transactions tabs)
// ─────────────────────────────────────────────────────────────────────────────

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  int _tabIndex = 0; // 0 = Transactions, 1 = Accounts
  bool _isLinking = false;
  Timer? _syncPollTimer;

  StreamSubscription<LinkEvent>? _streamEvent;
  StreamSubscription<LinkExit>? _streamExit;
  StreamSubscription<LinkSuccess>? _streamSuccess;

  @override
  void initState() {
    super.initState();
    _streamSuccess = PlaidLink.onSuccess.listen(_onPlaidSuccess);
    _streamEvent = PlaidLink.onEvent.listen(_onPlaidEvent);
    _streamExit = PlaidLink.onExit.listen(_onPlaidExit);
    Future.microtask(() async {
      if (ref.read(transactionsProvider).isStale) {
        await ref.read(transactionsProvider.notifier).fetch();
      }
      _syncPollIfNeeded();
    });
  }

  @override
  void dispose() {
    _streamSuccess?.cancel();
    _streamEvent?.cancel();
    _streamExit?.cancel();
    _syncPollTimer?.cancel();
    super.dispose();
  }

  void _syncPollIfNeeded() {
    final syncing = ref.read(transactionsProvider).syncingItemIds.isNotEmpty;
    if (syncing && _syncPollTimer == null) {
      _syncPollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
        await ref.read(accountsProvider.notifier).fetch();
        await ref.read(transactionsProvider.notifier).fetch();
        if (ref.read(transactionsProvider).syncingItemIds.isEmpty) {
          _syncPollTimer?.cancel();
          _syncPollTimer = null;
        }
      });
    }
  }

  Future<void> _startPlaidLink() async {
    setState(() => _isLinking = true);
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
      if (mounted) setState(() => _isLinking = false);
    }
  }

  void _onPlaidSuccess(LinkSuccess event) async {
    setState(() => _isLinking = true);
    try {
      await ApiService.exchangePublicToken(event.publicToken);
      await ref.read(accountsProvider.notifier).fetch();
      ref.read(syncPollerProvider.notifier).startPolling();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Account linked! Transactions are syncing.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLinking = false);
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
    final txState = ref.watch(transactionsProvider);

    ref.listen<TransactionsState>(transactionsProvider, (prev, next) {
      if (next.syncingItemIds.isNotEmpty) {
        _syncPollIfNeeded();
      } else {
        _syncPollTimer?.cancel();
        _syncPollTimer = null;
      }
      if (prev?.error == null && next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to retrieve transactions.')),
        );
      }
    });

    ref.listen<AccountsState>(accountsProvider, (prev, next) {
      if (prev?.error == null && next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to retrieve accounts.')),
        );
      }
    });

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: Stack(
        children: [
          Column(
            children: [
              _WalletHeader(
                tabIndex: _tabIndex,
                onTabChanged: (i) {
                  setState(() => _tabIndex = i);
                  if (i == 1 && ref.read(accountsProvider).isStale) {
                    ref.read(accountsProvider.notifier).fetch();
                  }
                },
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: context.nc.scaffold,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: _tabIndex == 0
                      ? TransactionsTab(
                          accountsState: accountsState,
                          txState: txState,
                          onRefresh: () =>
                              ref.read(transactionsProvider.notifier).fetch(),
                        )
                      : AccountsTab(
                          accountsState: accountsState,
                          onRefresh: () =>
                              ref.read(accountsProvider.notifier).fetch(),
                        ),
                ),
              ),
            ],
          ),
          if (_tabIndex == 1)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              right: 16,
              child: _FloatingLinkButton(
                isLoading: _isLinking,
                onTap: _startPlaidLink,
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Floating link button (Accounts tab)
// ─────────────────────────────────────────────────────────────────────────────

class _FloatingLinkButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onTap;

  const _FloatingLinkButton({required this.isLoading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: NafiaColors.brand,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: NafiaColors.brand.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: isLoading
            ? const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              )
            : const Icon(Icons.add_link_rounded, color: Colors.white, size: 24),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────────────

class _WalletHeader extends StatelessWidget {
  final int tabIndex;
  final ValueChanged<int> onTabChanged;

  const _WalletHeader({required this.tabIndex, required this.onTabChanged});

  @override
  Widget build(BuildContext context) {
    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Wallet',
                style: GoogleFonts.fraunces(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              SlidingTabBar(
                tabs: const ['Transactions', 'Accounts'],
                selectedIndex: tabIndex,
                onChanged: onTabChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
