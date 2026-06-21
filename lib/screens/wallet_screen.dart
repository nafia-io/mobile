import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:plaid_flutter/plaid_flutter.dart';
import '../config/theme.dart';
import '../widgets/islamic_header_background.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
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
  int _tabIndex = 0; // 0 = Accounts, 1 = Transactions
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
      await ref.read(accountsProvider.notifier).fetch();
      await ref.read(transactionsProvider.notifier).fetch();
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
      backgroundColor: kIslamicHeaderScaffoldBg,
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
                color: Color(0xFFF4F5FA),
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: _tabIndex == 0
                  ? _AccountsTab(
                      accountsState: accountsState,
                      isLinking: _isLinking,
                      onLinkTap: _startPlaidLink,
                    )
                  : _TransactionsTab(
                      accountsState: accountsState,
                      txState: txState,
                      onRefresh: () async {
                        await ref.read(accountsProvider.notifier).fetch();
                        await ref.read(transactionsProvider.notifier).fetch();
                      },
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
              const Text(
                'Wallet',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 16),
              // Segmented control
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _SegmentTab(
                      label: 'Accounts',
                      selected: tabIndex == 0,
                      onTap: () => onTabChanged(0),
                    ),
                    _SegmentTab(
                      label: 'Transactions',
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
            borderRadius: BorderRadius.circular(10),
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

class _TransactionsTab extends StatefulWidget {
  final AccountsState accountsState;
  final TransactionsState txState;
  final Future<void> Function() onRefresh;

  const _TransactionsTab({
    required this.accountsState,
    required this.txState,
    required this.onRefresh,
  });

  @override
  State<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends State<_TransactionsTab> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Transaction> get _filtered {
    final all = widget.txState.transactions;
    if (_query.isEmpty) return all;
    final q = _query.toLowerCase();
    return all
        .where((tx) =>
            tx.title.toLowerCase().contains(q) ||
            (tx.categoryName ?? tx.category).toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accountsState.accounts;

    return Column(
      children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: NafiaColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: NafiaShadows.card,
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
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
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: NafiaColors.textMuted,
                        size: 20,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: NafiaColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: NafiaShadows.card,
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: NafiaColors.textSecondary,
                  size: 20,
                ),
              ),
            ],
          ),
        ),

        // List
        Expanded(
          child: widget.txState.isLoading && widget.txState.transactions.isEmpty
              ? const Center(
                  child: CircularProgressIndicator(color: NafiaColors.brand),
                )
              : accounts.isEmpty
                  ? const _NoAccountsPlaceholder()
                  : RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: widget.onRefresh,
                      child: _filtered.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height: 300,
                                  child: Center(
                                    child: widget.txState.syncingItemIds
                                            .isNotEmpty
                                        ? Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: const [
                                              CircularProgressIndicator(
                                                  color: NafiaColors.brand),
                                              SizedBox(height: 16),
                                              Text(
                                                'Fetching your transactions…',
                                                style: TextStyle(
                                                    color: NafiaColors
                                                        .textSecondary,
                                                    fontSize: 14),
                                              ),
                                            ],
                                          )
                                        : const Text(
                                            'No transactions found',
                                            style: TextStyle(
                                                color: NafiaColors.textMuted,
                                                fontSize: 14),
                                          ),
                                  ),
                                ),
                              ],
                            )
                          : _FlatTransactionList(
                              transactions: _filtered,
                              onRefresh: widget.onRefresh,
                            ),
                    ),
        ),
      ],
    );
  }
}

class _FlatTransactionList extends StatelessWidget {
  final List<Transaction> transactions;
  final Future<void> Function() onRefresh;

  const _FlatTransactionList({
    required this.transactions,
    required this.onRefresh,
  });

  static Color _categoryColor(String category) {
    const palette = [
      Color(0xFF4F46E5),
      Color(0xFF059669),
      Color(0xFF3B82F6),
      Color(0xFFF59E0B),
      Color(0xFF7C3AED),
      Color(0xFFEC4899),
      Color(0xFF0891B2),
      Color(0xFF65A30D),
    ];
    return palette[category.hashCode.abs() % palette.length];
  }

  static IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('food') ||
        lower.contains('grocer') ||
        lower.contains('restaurant')) {
      return Icons.shopping_cart_outlined;
    } else if (lower.contains('transport') ||
        lower.contains('uber') ||
        lower.contains('lyft')) {
      return Icons.directions_car_outlined;
    } else if (lower.contains('entertain') ||
        lower.contains('netflix') ||
        lower.contains('spotify')) {
      return Icons.play_circle_outline_rounded;
    } else if (lower.contains('shop') || lower.contains('amazon')) {
      return Icons.shopping_bag_outlined;
    } else if (lower.contains('health') || lower.contains('medical')) {
      return Icons.fitness_center_rounded;
    } else if (lower.contains('charit') || lower.contains('donat')) {
      return Icons.volunteer_activism_outlined;
    } else if (lower.contains('income') ||
        lower.contains('salary') ||
        lower.contains('deposit')) {
      return Icons.credit_card_outlined;
    }
    return Icons.receipt_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('yyyy-MM-dd');
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      itemCount: transactions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final tx = transactions[i];
        final isIncome = tx.type == TransactionType.income;
        final category = tx.categoryName ?? tx.category;
        final color =
            isIncome ? NafiaColors.positive : _categoryColor(tx.category);
        final icon = isIncome
            ? Icons.credit_card_outlined
            : _categoryIcon(tx.category);
        final iconUrl = tx.categoryIconUrl;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: NafiaColors.surface,
            borderRadius: BorderRadius.circular(18),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              // Icon
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: iconUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image.network(
                          iconUrl,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Icon(icon, color: color, size: 20),
                        ),
                      )
                    : Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              // Title + category · date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$category · ${dateFmt.format(tx.date)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Amount
              Text(
                '${isIncome ? '+' : '-'}${currFmt.format(tx.amount)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isIncome
                      ? NafiaColors.positive
                      : NafiaColors.textPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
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
