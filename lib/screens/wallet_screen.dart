import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:plaid_flutter/plaid_flutter.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/islamic_header_background.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_poller_provider.dart';
import '../providers/transactions_provider.dart';
import '../services/api_service.dart';
import '../widgets/sync_banner.dart';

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
      final txState = ref.read(transactionsProvider);
      if (txState.transactions.isEmpty && !txState.isLoading) {
        await ref.read(accountsProvider.notifier).fetch();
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

    ref.listen<TransactionsState>(transactionsProvider, (_, next) {
      if (next.syncingItemIds.isNotEmpty) {
        _syncPollIfNeeded();
      } else {
        _syncPollTimer?.cancel();
        _syncPollTimer = null;
      }
    });

    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      body: Column(
        children: [
          // ── Dark header ──────────────────────────────────────────────────
          _WalletHeader(
            tabIndex: _tabIndex,
            onTabChanged: (i) => setState(() => _tabIndex = i),
          ),

          // ── White body ───────────────────────────────────────────────────
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                color: NafiaColors.scaffold,
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: _tabIndex == 0
                  ? _TransactionsTab(
                      accountsState: accountsState,
                      txState: txState,
                      onRefresh: () async {
                        await ref.read(accountsProvider.notifier).fetch();
                        await ref.read(transactionsProvider.notifier).fetch();
                      },
                    )
                  : _AccountsTab(
                      accountsState: accountsState,
                      isLinking: _isLinking,
                      onLinkTap: _startPlaidLink,
                    ),
            ),
          ),
        ],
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
              // Segmented control
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    _SegmentTab(
                      label: 'Transactions',
                      selected: tabIndex == 0,
                      onTap: () => onTabChanged(0),
                    ),
                    _SegmentTab(
                      label: 'Accounts',
                      selected: tabIndex == 1,
                      onTap: () => onTabChanged(1),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: selected
                  ? NafiaColors.brand
                  : Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Accounts Tab
// ─────────────────────────────────────────────────────────────────────────────

class _AccountsTab extends StatelessWidget {
  final AccountsState accountsState;
  final bool isLinking;
  final VoidCallback onLinkTap;

  const _AccountsTab({
    required this.accountsState,
    required this.isLinking,
    required this.onLinkTap,
  });

  @override
  Widget build(BuildContext context) {
    final accounts = accountsState.accounts;

    if (accountsState.isLoading && accounts.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: NafiaColors.brand),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
      children: [
        ...accounts.map(
          (a) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _WalletAccountCard(
              account: a,
              isSyncing: accountsState.syncingItemIds.contains(a.itemId),
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Connect account button (dashed border)
        _ConnectAccountButton(
          isLoading: isLinking,
          onTap: onLinkTap,
        ),
        const SizedBox(height: 16),
        // Security info card
        _SecurityInfoCard(),
      ],
    );
  }
}

class _WalletAccountCard extends StatelessWidget {
  final Account account;
  final bool isSyncing;

  const _WalletAccountCard({
    required this.account,
    required this.isSyncing,
  });

  static IconData _accountIcon(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit')) return Icons.credit_card_rounded;
    if (t.contains('invest') || t.contains('brokerage')) {
      return Icons.trending_up_rounded;
    }
    if (t.contains('saving')) return Icons.savings_rounded;
    return Icons.account_balance_wallet_rounded;
  }

  static Color _accountColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit')) return const Color(0xFFEF4444);
    if (t.contains('invest') || t.contains('brokerage')) {
      return const Color(0xFF7C3AED);
    }
    if (t.contains('saving')) return const Color(0xFF0EA5E9);
    return const Color(0xFF0D9488); // teal for checking/default
  }

  static String _accountTypeLabel(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit')) return 'Credit';
    if (t.contains('invest') || t.contains('brokerage')) return 'Investment';
    if (t.contains('saving')) return 'Savings';
    return 'Checking';
  }

  @override
  Widget build(BuildContext context) {
    final isCredit = account.balance < 0;
    final color = _accountColor(account.type);
    final icon = _accountIcon(account.type);
    final typeLabel = _accountTypeLabel(account.type);
    final currFmt =
        NumberFormat.currency(symbol: r'$', decimalDigits: 2);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          // Icon
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          // Name + mask
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account.institution,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ),
                    const Text(
                      ' ···',
                      style: TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                    Text(
                      account.mask,
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Balance + type
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (isSyncing)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: NafiaColors.brand,
                  ),
                )
              else
                Text(
                  '${isCredit ? '-' : ''}${currFmt.format(account.balance.abs())}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isCredit
                        ? NafiaColors.negative
                        : NafiaColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
              const SizedBox(height: 3),
              Text(
                typeLabel,
                style: const TextStyle(
                  fontSize: 12,
                  color: NafiaColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConnectAccountButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onTap;

  const _ConnectAccountButton({
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: NafiaColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: NafiaColors.brand.withValues(alpha: 0.35),
            width: 1.5,
            // Dart doesn't support CSS-style dashed borders natively,
            // so we use a thin solid brand border with a light bg instead.
          ),
        ),
        child: isLoading
            ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: NafiaColors.brand,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.add_rounded, color: NafiaColors.brand, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Connect Account via Plaid',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: NafiaColors.brand,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SecurityInfoCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: NafiaColors.brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: NafiaColors.brand.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_outlined,
            color: NafiaColors.brand,
            size: 18,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bank-level security',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.brand,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'We use Plaid to securely connect your accounts. Your credentials are never stored.',
                  style: TextStyle(
                    fontSize: 12,
                    color: NafiaColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Transactions Tab
// ─────────────────────────────────────────────────────────────────────────────

class _TransactionsTab extends ConsumerStatefulWidget {
  final AccountsState accountsState;
  final TransactionsState txState;
  final Future<void> Function() onRefresh;

  const _TransactionsTab({
    required this.accountsState,
    required this.txState,
    required this.onRefresh,
  });

  @override
  ConsumerState<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<_TransactionsTab> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openFilterSheet() async {
    final notifier = ref.read(transactionsProvider.notifier);
    final current = widget.txState.filter;
    final categories = ref.read(categoriesProvider);
    final result = await showModalBottomSheet<TransactionFilter>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      builder: (_) => _FilterSheet(initial: current, categories: categories),
    );
    // result is always non-null — sheet pops with the current state on any dismiss
    if (result != null) notifier.applyFilter(result);
  }

  @override
  Widget build(BuildContext context) {
    final txState = widget.txState;
    final accounts = widget.accountsState.accounts;
    final filter = txState.filter;
    final activeCount = filter.activeCount;

    return Column(
      children: [
        // Search bar + filter button — hidden when no accounts are linked
        if (accounts.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 44,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: NafiaColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: NafiaShadows.card,
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      const Icon(
                        Icons.search_rounded,
                        color: NafiaColors.textMuted,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) => ref
                              .read(transactionsProvider.notifier)
                              .onSearchChanged(v),
                          style: const TextStyle(
                            fontSize: 14,
                            color: NafiaColors.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Search transactions...',
                            hintStyle: TextStyle(
                              fontSize: 14,
                              color: NafiaColors.textMuted,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_searchController.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            ref
                                .read(transactionsProvider.notifier)
                                .onSearchChanged('');
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: NafiaColors.textMuted,
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: _openFilterSheet,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: activeCount > 0 ? NafiaColors.brand : NafiaColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: NafiaShadows.card,
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        color: activeCount > 0 ? Colors.white : NafiaColors.textSecondary,
                        size: 20,
                      ),
                    ),
                    if (activeCount > 0)
                      Positioned(
                        top: -4,
                        right: -4,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: const BoxDecoration(
                            color: NafiaColors.gold,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              '$activeCount',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Active filter chips row — removed; count badge on icon is enough

        // List
        Expanded(
          child: txState.isLoading && txState.transactions.isEmpty
              ? const _TransactionSkeletonList()
              : accounts.isEmpty
                  ? CustomScrollView(
                      slivers: [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: const _NoAccountsPlaceholder(),
                        ),
                      ],
                    )
                  : RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: widget.onRefresh,
                      child: txState.transactions.isEmpty
                          ? CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: txState.syncingItemIds.isNotEmpty
                                        ? Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: const [
                                              CircularProgressIndicator(color: NafiaColors.brand),
                                              SizedBox(height: 16),
                                              Text(
                                                'Fetching your transactions…',
                                                style: TextStyle(color: NafiaColors.textSecondary, fontSize: 14),
                                              ),
                                            ],
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 64,
                                                height: 64,
                                                decoration: const BoxDecoration(
                                                  color: NafiaColors.muted,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.receipt_long_outlined,
                                                  size: 28,
                                                  color: NafiaColors.textMuted,
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'No transactions found',
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: NafiaColors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Try adjusting your filters\nor search query',
                                                textAlign: TextAlign.center,
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 13,
                                                  color: NafiaColors.textMuted,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ],
                            )
                          : NotificationListener<ScrollNotification>(
                              onNotification: (n) {
                                if (n is ScrollEndNotification &&
                                    n.metrics.pixels >=
                                        n.metrics.maxScrollExtent - 200) {
                                  ref
                                      .read(transactionsProvider.notifier)
                                      .loadMore();
                                }
                                return false;
                              },
                              child: _GroupedTransactionList(
                                transactions: txState.transactions,
                                onRefresh: widget.onRefresh,
                                isLoadingMore: txState.isLoadingMore,
                              ),
                            ),
                    ),
        ),
      ],
    );
  }
}

class _GroupedTransactionList extends ConsumerWidget {
  final List<Transaction> transactions;
  final Future<void> Function() onRefresh;
  final bool isLoadingMore;

  const _GroupedTransactionList({
    required this.transactions,
    required this.onRefresh,
    required this.isLoadingMore,
  });

  static Color _categoryColor(String category) {
    const palette = [
      Color(0xFF4F46E5), Color(0xFF059669), Color(0xFF3B82F6),
      Color(0xFFF59E0B), Color(0xFF7C3AED), Color(0xFFEC4899),
      Color(0xFF0891B2), Color(0xFF65A30D),
    ];
    return palette[category.hashCode.abs() % palette.length];
  }

  static IconData _categoryIcon(String category) {
    final l = category.toLowerCase();
    if (l.contains('food') || l.contains('grocer') || l.contains('restaurant')) return Icons.shopping_cart_outlined;
    if (l.contains('transport') || l.contains('uber') || l.contains('lyft')) return Icons.directions_car_outlined;
    if (l.contains('entertain') || l.contains('netflix') || l.contains('spotify')) return Icons.play_circle_outline_rounded;
    if (l.contains('shop') || l.contains('amazon')) return Icons.shopping_bag_outlined;
    if (l.contains('health') || l.contains('medical')) return Icons.fitness_center_rounded;
    if (l.contains('charit') || l.contains('donat')) return Icons.volunteer_activism_outlined;
    if (l.contains('income') || l.contains('salary') || l.contains('deposit')) return Icons.credit_card_outlined;
    return Icons.receipt_outlined;
  }

  /// Returns "Today", "Yesterday", or e.g. "Mon, Jun 23" for same year,
  /// or "Mon, Jun 23, 2024" if it's a different year — always exact.
  static String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (date.year == now.year) return DateFormat('EEEE, MMMM d').format(date);
    return DateFormat('EEEE, MMMM d, yyyy').format(date);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(categoryNamesProvider);
    final items = <Object>[];
    String? lastLabel;
    for (final tx in transactions) {
      final label = _dateLabel(tx.date);
      if (label != lastLabel) {
        items.add(label);
        lastLabel = label;
      }
      items.add(tx);
    }
    // Append sentinel for load-more skeletons.
    if (isLoadingMore) {
      for (var i = 0; i < 3; i++) items.add(_SkeletonSentinel(i));
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20, 8, 20, MediaQuery.of(context).padding.bottom + 24,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];

        // ── Date header ──────────────────────────────────────────────────────
        if (item is String) {
          return Padding(
            padding: EdgeInsets.only(
              top: i == 0 ? 4 : 20,
              bottom: 10,
            ),
            child: Text(
              item,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          );
        }

        // ── Load-more skeleton ───────────────────────────────────────────────
        if (item is _SkeletonSentinel) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: const _TransactionSkeleton(),
          );
        }

        // ── Transaction card ─────────────────────────────────────────────────
        final tx = item as Transaction;
        final isIncome = tx.type == TransactionType.income;
        final category = names[tx.categoryName] ?? tx.categoryName;
        final color = isIncome ? NafiaColors.brand : _categoryColor(category);
        final icon = isIncome ? Icons.credit_card_outlined : _categoryIcon(category);
        final iconUrl = tx.categoryIconUrl;
        // Show time only when Plaid provides a full timestamp
        final hasTime = tx.datetime != null;
        final timeStr = hasTime ? DateFormat.jm().format(tx.datetime!) : null;
        final subtitle = timeStr != null ? '$category · $timeStr' : category;
        final amountDisplay = '${isIncome ? '+' : '-'}${NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(tx.amount)}';

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: NafiaColors.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: iconUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            iconUrl,
                            width: 40, height: 40, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(icon, color: color, size: 18),
                          ),
                        )
                      : Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: NafiaColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  amountDisplay,
                  style: GoogleFonts.dmMono(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isIncome ? NafiaColors.brand : NafiaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// Sentinel to distinguish load-more slots from real items in the flat list.
class _SkeletonSentinel {
  final int index;
  const _SkeletonSentinel(this.index);
}

class _NoAccountsPlaceholder extends StatelessWidget {
  const _NoAccountsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: NafiaColors.surfaceElevated,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.account_balance_outlined,
              size: 32,
              color: NafiaColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No accounts connected',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NafiaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Link a bank account to see your transactions',
            style: TextStyle(fontSize: 14, color: NafiaColors.textMuted),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Transaction skeleton card — mirrors the real card layout with a pulse
// ─────────────────────────────────────────────────────────────────────────────

// ── Full-screen skeleton list shown on initial load and search reset ──────────

class _TransactionSkeletonList extends StatelessWidget {
  const _TransactionSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      itemCount: 8,
      itemBuilder: (context, i) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: i % 4 == 0
              ? _SkeletonDateHeader(wide: i == 0)
              : const _TransactionSkeleton(),
        );
      },
    );
  }
}

class _SkeletonDateHeader extends StatefulWidget {
  final bool wide;
  const _SkeletonDateHeader({required this.wide});

  @override
  State<_SkeletonDateHeader> createState() => _SkeletonDateHeaderState();
}

class _SkeletonDateHeaderState extends State<_SkeletonDateHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.25, end: 0.6).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _opacity,
      builder: (_, __) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: Opacity(
          opacity: _opacity.value,
          child: Container(
            height: 12,
            width: widget.wide ? 56 : 88,
            decoration: BoxDecoration(
              color: NafiaColors.borderLight,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Single skeleton card ───────────────────────────────────────────────────────

class _TransactionSkeleton extends StatefulWidget {
  const _TransactionSkeleton();

  @override
  State<_TransactionSkeleton> createState() => _TransactionSkeletonState();
}

class _TransactionSkeletonState extends State<_TransactionSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _opacity,
      builder: (context, _) => Opacity(
        opacity: _opacity.value,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: NafiaColors.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              // Icon placeholder
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: NafiaColors.borderLight,
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              const SizedBox(width: 14),
              // Text placeholders
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 13,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: NafiaColors.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 11,
                      width: 100,
                      decoration: BoxDecoration(
                        color: NafiaColors.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Amount placeholder
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    height: 13,
                    width: 60,
                    decoration: BoxDecoration(
                      color: NafiaColors.borderLight,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 11,
                    width: 40,
                    decoration: BoxDecoration(
                      color: NafiaColors.borderLight,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Active Filter Chips Row
// ─────────────────────────────────────────────────────────────────────────────

class _ActiveFilterChips extends StatelessWidget {
  final TransactionFilter filter;
  final void Function(TransactionFilter) onRemove;

  const _ActiveFilterChips({required this.filter, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    if (filter.sortBy != 'newest') {
      chips.add(_chip(
        label: _sortLabel(filter.sortBy),
        onRemove: () => onRemove(filter.copyWith(sortBy: 'newest')),
      ));
    }
    if (filter.month != null) {
      chips.add(_chip(
        label: DateFormat.MMM().format(DateTime(0, filter.month!)),
        onRemove: () => onRemove(filter.copyWith(clearMonth: true)),
      ));
    }
    if (filter.type != null) {
      chips.add(_chip(
        label: _capitalize(filter.type!),
        onRemove: () => onRemove(filter.copyWith(clearType: true)),
      ));
    }
    if (filter.category != null) {
      chips.add(_chip(
        label: _formatPrimary(filter.category!),
        onRemove: () => onRemove(filter.copyWith(clearCategory: true)),
      ));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: chips),
      ),
    );
  }

  Widget _chip({required String label, required VoidCallback onRemove}) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: NafiaColors.brand.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: NafiaColors.brand.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: NafiaColors.brand,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(Icons.close_rounded, size: 14, color: NafiaColors.brand),
          ),
        ],
      ),
    );
  }

  static String _sortLabel(String s) => switch (s) {
    'oldest' => 'Oldest First',
    'highest' => 'Highest Amount',
    'lowest' => 'Lowest Amount',
    _ => 'Newest First',
  };

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// Converts "FOOD_AND_DRINK" → "Food & Drink", etc.
  static String _formatPrimary(String key) => formatPrimaryCategory(key);
}

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Converts a Plaid PRIMARY category key to a human-readable label.
/// e.g. "FOOD_AND_DRINK" → "Food & Drink", "RENT_AND_UTILITIES" → "Rent & Utilities"
String formatPrimaryCategory(String key) {
  const connectors = {'AND': '&', 'AND_NON': '& Non'};
  return key
      .split('_')
      .map((w) => connectors[w] ?? (w[0] + w.substring(1).toLowerCase()))
      .join(' ');
}

// ─────────────────────────────────────────────────────────────────────────────
// Filter Sheet (bottom sheet)
// ─────────────────────────────────────────────────────────────────────────────

class _FilterSheet extends StatefulWidget {
  final TransactionFilter initial;
  final List<String> categories;

  const _FilterSheet({required this.initial, required this.categories});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _sortBy;
  late int? _month;
  late String? _type;
  late String? _category;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const _sortOptions = [
    ('newest', 'Newest First'),
    ('oldest', 'Oldest First'),
    ('highest', 'Highest Amount'),
    ('lowest', 'Lowest Amount'),
  ];

  static const _typeOptions = [
    (null, 'All'),
    ('income', 'Income'),
    ('expense', 'Expenses'),
  ];

  @override
  void initState() {
    super.initState();
    _sortBy   = widget.initial.sortBy;
    _month    = widget.initial.month;
    _type     = widget.initial.type;
    _category = widget.initial.category;
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: NafiaColors.textSecondary,
        letterSpacing: 0.4,
      ),
    ),
  );

  Widget _sortButton(String value, String label) {
    final active = _sortBy == value;
    return GestureDetector(
      onTap: () => setState(() => _sortBy = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : NafiaColors.muted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : NafiaColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _pill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : NafiaColors.muted,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : NafiaColors.textMuted,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.70),
      decoration: const BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: NafiaColors.muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Title
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Filter Transactions',
                style: GoogleFonts.fraunces(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textPrimary,
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: NafiaColors.border),

          // Scrollable content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sort By — 2×2 grid as two explicit Rows
                  _sectionTitle('SORT BY'),
                  Row(
                    children: [
                      Expanded(child: _sortButton('newest', 'Newest First')),
                      const SizedBox(width: 10),
                      Expanded(child: _sortButton('oldest', 'Oldest First')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _sortButton('highest', 'Highest Amount')),
                      const SizedBox(width: 10),
                      Expanded(child: _sortButton('lowest', 'Lowest Amount')),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Month
                  _sectionTitle('MONTH'),
                  Wrap(
                    children: [
                      _pill('All', _month == null,
                          () => setState(() => _month = null)),
                      for (var i = 0; i < _months.length; i++)
                        _pill(
                          _months[i],
                          _month == i + 1,
                          () => setState(() =>
                              _month = (_month == i + 1) ? null : i + 1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Transaction Type
                  _sectionTitle('TRANSACTION TYPE'),
                  Row(
                    children: _typeOptions.map((o) {
                      final active = _type == o.$1;
                      final isLast = o == _typeOptions.last;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: isLast ? 0 : 8),
                          child: GestureDetector(
                            onTap: () => setState(() => _type = o.$1),
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: active
                                    ? NafiaColors.brand
                                    : NafiaColors.muted,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                o.$2,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? Colors.white
                                      : NafiaColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  // Category
                  if (widget.categories.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('CATEGORY'),
                    Wrap(
                      children: [
                        _pill('All', _category == null,
                            () => setState(() => _category = null)),
                        for (final cat in widget.categories)
                          _pill(
                            formatPrimaryCategory(cat),
                            _category == cat,
                            () => setState(() =>
                                _category = (_category == cat) ? null : cat),
                          ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),

          // Bottom action bar
          const Divider(height: 1, color: NafiaColors.border),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomPadding),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(
                      const TransactionFilter(),
                    ),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        border: Border.all(color: NafiaColors.border, width: 1.5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: NafiaColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(
                      TransactionFilter(
                        sortBy: _sortBy,
                        month: _month,
                        type: _type,
                        category: _category,
                      ),
                    ),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: NafiaColors.brand,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ); // Container
  }
}
