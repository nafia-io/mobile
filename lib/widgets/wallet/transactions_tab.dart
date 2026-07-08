import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/budget.dart';
import '../../models/transaction.dart';
import '../../models/transaction_filter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';
import '../transaction_detail_sheet.dart';
import '../wallet_transaction_card.dart';
import '../transaction_skeletons.dart';

class TransactionsTab extends ConsumerStatefulWidget {
  final AccountsState accountsState;
  final TransactionsState txState;
  final Future<void> Function() onRefresh;

  const TransactionsTab({
    super.key,
    required this.accountsState,
    required this.txState,
    required this.onRefresh,
  });

  @override
  ConsumerState<TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<TransactionsTab> {
  final _searchController = TextEditingController();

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
      builder: (_) =>
          _FilterSheet(initial: current, categories: categories),
    );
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
                      color: context.nc.surface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: NafiaShadows.card,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Icon(
                          Icons.search_rounded,
                          color: context.nc.textMuted,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (v) => ref
                                .read(transactionsProvider.notifier)
                                .onSearchChanged(v),
                            style: TextStyle(
                              fontSize: 14,
                              color: context.nc.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search transactions...',
                              hintStyle: TextStyle(
                                fontSize: 14,
                                color: context.nc.textMuted,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                              isDense: true,
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _searchController,
                          builder: (_, value, __) => value.text.isNotEmpty
                              ? GestureDetector(
                                  onTap: () {
                                    _searchController.clear();
                                    ref
                                        .read(transactionsProvider.notifier)
                                        .onSearchChanged('');
                                  },
                                  child: Padding(
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 10),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: context.nc.textMuted,
                                    ),
                                  ),
                                )
                              : const SizedBox(width: 12),
                        ),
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
                          color: activeCount > 0
                              ? NafiaColors.brand
                              : context.nc.surface,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: NafiaShadows.card,
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          color: activeCount > 0
                              ? Colors.white
                              : context.nc.textSecondary,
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
        Expanded(
          child: txState.isLoading && txState.transactions.isEmpty
              ? const TransactionSkeletonList()
              : (txState.error != null || widget.accountsState.error != null) &&
                      txState.transactions.isEmpty
                  ? RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: widget.onRefresh,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(child: _ErrorPlaceholder()),
                          ),
                        ],
                      ),
                    )
                  : accounts.isEmpty &&
                          widget.accountsState.lastFetchedAt != null
                  ? CustomScrollView(
                      slivers: const [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: _NoAccountsPlaceholder(),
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
                                        ? const Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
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
                                        : Column(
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
                                                  Icons.receipt_long_outlined,
                                                  size: 28,
                                                  color: context.nc.textMuted,
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'No transactions found',
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: context.nc.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Try adjusting your filters\nor search query',
                                                textAlign: TextAlign.center,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  fontSize: 13,
                                                  color: context.nc.textMuted,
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

class _SkeletonSentinel {
  final int index;
  const _SkeletonSentinel(this.index);
}

// ── Grouped transaction list ──────────────────────────────────────────────────

class _GroupedTransactionList extends StatelessWidget {
  final List<Transaction> transactions;
  final Future<void> Function() onRefresh;
  final bool isLoadingMore;

  const _GroupedTransactionList({
    required this.transactions,
    required this.onRefresh,
    required this.isLoadingMore,
  });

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
  Widget build(BuildContext context) {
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

        if (item is String) {
          return Padding(
            padding: EdgeInsets.only(top: i == 0 ? 4 : 20, bottom: 10),
            child: Text(
              item,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          );
        }

        if (item is _SkeletonSentinel) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: TransactionSkeleton(),
          );
        }

        final tx = item as Transaction;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: WalletTransactionCard(
            tx: tx,
            onTap: () => showTransactionDetail(context, tx),
          ),
        );
      },
    );
  }
}

// ── Error placeholder ─────────────────────────────────────────────────────────

class _ErrorPlaceholder extends StatelessWidget {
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
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Swipe down and try again, inshAllah.',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: context.nc.textMuted,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

// ── No accounts placeholder ───────────────────────────────────────────────────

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
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              Icons.account_balance_outlined,
              size: 32,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No accounts connected',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Link a bank account to see your transactions',
            style: TextStyle(fontSize: 14, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }
}


// ── Filter sheet ──────────────────────────────────────────────────────────────

class _FilterSheet extends StatefulWidget {
  final TransactionFilter initial;
  final List<CategoryInfo> categories;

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

  static const _typeOptions = [
    (null, 'All'),
    ('income', 'Income'),
    ('expense', 'Expenses'),
  ];

  @override
  void initState() {
    super.initState();
    _sortBy = widget.initial.sortBy;
    _month = widget.initial.month;
    _type = widget.initial.type;
    _category = widget.initial.category;
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: context.nc.textSecondary,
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
          color: active ? NafiaColors.brand : context.nc.muted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : context.nc.textMuted,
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
          color: active ? NafiaColors.brand : context.nc.muted,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : context.nc.textMuted,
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
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Filter Transactions',
                style: GoogleFonts.fraunces(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('SORT BY'),
                  Row(
                    children: [
                      Expanded(
                          child: _sortButton('newest', 'Newest First')),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _sortButton('oldest', 'Oldest First')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                          child: _sortButton('highest', 'Highest Amount')),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _sortButton('lowest', 'Lowest Amount')),
                    ],
                  ),
                  const SizedBox(height: 20),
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
                                    : context.nc.muted,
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
                                      : context.nc.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (widget.categories.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('CATEGORY'),
                    Wrap(
                      children: [
                        _pill('All', _category == null,
                            () => setState(() => _category = null)),
                        for (final cat in widget.categories)
                          _pill(
                            cat.name,
                            _category == cat.id,
                            () => setState(() => _category =
                                (_category == cat.id) ? null : cat.id),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border),
          Padding(
            padding:
                EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomPadding),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context)
                        .pop(const TransactionFilter()),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: context.nc.border, width: 1.5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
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
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Converts a Plaid PRIMARY category key to a human-readable label.
/// e.g. "FOOD_AND_DRINK" → "Food & Drink"
String formatPrimaryCategory(String key) {
  const connectors = {'AND': '&', 'AND_NON': '& Non'};
  return key
      .split('_')
      .map((w) => connectors[w] ?? (w[0] + w.substring(1).toLowerCase()))
      .join(' ');
}
